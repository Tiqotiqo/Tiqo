#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <windowsx.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  island_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "tiqo/island",
          &flutter::StandardMethodCodec::GetInstance());
  island_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleIsland(call, std::move(result));
  });
  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "tiqo/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleWindow(call, std::move(result));
  });
  view_ = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(view_);
  // La vista de Flutter tapa toda la ventana: en las zonas de arrastre contesta HTTRANSPARENT para
  // que la pregunta llegue a la ventana padre, que dice HTCAPTION.
  // (Subclase clásica: SetWindowSubclass necesita Common Controls 6 y aquí no hacía nada.)
  view_owner_ = this;
  view_proc_ = reinterpret_cast<WNDPROC>(
      SetWindowLongPtr(view_, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(&FlutterWindow::ViewProc)));

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::HandleIsland(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto& method = call.method_name();
  const auto* args = call.arguments();
  if (method == "open") {
    if (!island_) {
      int64_t id = 0;
      if (const auto* low = std::get_if<int32_t>(args)) id = *low;
      if (const auto* wide = std::get_if<int64_t>(args)) id = *wide;
      island_ = std::make_unique<IslandWindow>(
          FlutterDesktopEngineForId(id), [this](const char* event, bool on) {
            if (island_channel_) {
              island_channel_->InvokeMethod(
                  event, std::make_unique<flutter::EncodableValue>(on));
            }
          });
      if (!island_->Create()) {
        island_ = nullptr;
        result->Error("island", "Could not create the island window");
        return;
      }
    }
    result->Success(flutter::EncodableValue(island_->view_id()));
    return;
  }
  if (method == "close") {
    island_ = nullptr;
    result->Success();
    return;
  }
  if (method == "app") {
    BringToFront();
    result->Success();
    return;
  }
  if (!island_) {
    result->Success();
    return;
  }
  if (method == "shape") {
    std::vector<POINT> points;
    if (const auto* list = std::get_if<std::vector<int32_t>>(args)) {
      for (size_t i = 0; i + 1 < list->size(); i += 2) {
        points.push_back({(*list)[i], (*list)[i + 1]});
      }
    }
    island_->SetShape(points);
  } else if (method == "keyboard") {
    const auto* take = std::get_if<bool>(args);
    island_->TakeKeyboard(take != nullptr && *take);
  } else if (method == "size") {
    if (const auto* list = std::get_if<std::vector<int32_t>>(args)) {
      if (list->size() == 2) island_->SetSize((*list)[0], (*list)[1]);
    }
  } else {
    result->NotImplemented();
    return;
  }
  result->Success();
}

bool FlutterWindow::InDragZone(HWND hwnd, LPARAM screen_point) const {
  if (drag_zones_.empty()) return false;
  POINT pt{GET_X_LPARAM(screen_point), GET_Y_LPARAM(screen_point)};
  ScreenToClient(hwnd, &pt);
  for (const auto& r : drag_zones_) {
    if (PtInRect(&r, pt)) return true;
  }
  return false;
}

FlutterWindow* FlutterWindow::view_owner_ = nullptr;
WNDPROC FlutterWindow::view_proc_ = nullptr;

LRESULT CALLBACK FlutterWindow::ViewProc(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == WM_NCHITTEST && view_owner_ && view_owner_->InDragZone(hwnd, lparam)) {
    return HTTRANSPARENT;
  }
  return CallWindowProc(view_proc_, hwnd, message, wparam, lparam);
}

void FlutterWindow::HandleWindow(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  HWND hwnd = GetHandle();
  const auto& method = call.method_name();
  if (hwnd == nullptr) {
    result->Success();
    return;
  }
  if (method == "zones") {
    drag_zones_.clear();
    if (const auto* list = std::get_if<std::vector<int32_t>>(call.arguments())) {
      for (size_t i = 0; i + 3 < list->size(); i += 4) {
        drag_zones_.push_back({(*list)[i], (*list)[i + 1], (*list)[i] + (*list)[i + 2], (*list)[i + 1] + (*list)[i + 3]});
      }
    }
  } else if (method == "drag") {
    // Arrastre desde una cabecera con botones: se hace aquí, en el hilo de la ventana (desde Dart, con
    // otro hilo, la captura del ratón no se soltaba y a veces no se movía o se comía el siguiente clic).
    if (GetAsyncKeyState(VK_LBUTTON) & 0x8000) {
      ReleaseCapture();
      SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
      // Windows se queda el «soltar» del bucle de mover: se lo damos a Flutter para que no crea que
      // el botón sigue pulsado.
      if (view_) {
        POINT pt;
        GetCursorPos(&pt);
        ScreenToClient(view_, &pt);
        PostMessage(view_, WM_LBUTTONUP, 0, MAKELPARAM(pt.x, pt.y));
      }
    }
  } else if (method == "minimize") {
    ShowWindow(hwnd, SW_MINIMIZE);
  } else if (method == "maximize") {
    ShowWindow(hwnd, IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
  } else if (method == "close") {
    PostMessage(hwnd, WM_CLOSE, 0, 0);
  } else if (method == "isMaximized") {
    result->Success(flutter::EncodableValue(IsZoomed(hwnd) != 0));
    return;
  } else {
    result->NotImplemented();
    return;
  }
  result->Success();
}

void FlutterWindow::BringToFront() {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr) return;
  if (IsIconic(hwnd)) ShowWindow(hwnd, SW_RESTORE);
  if (!IsWindowVisible(hwnd)) ShowWindow(hwnd, SW_SHOW);
  SetForegroundWindow(hwnd);
}

void FlutterWindow::OnDestroy() {
  if (view_ && view_proc_) {
    SetWindowLongPtr(view_, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(view_proc_));
  }
  view_owner_ = nullptr;
  window_channel_ = nullptr;
  island_channel_ = nullptr;
  island_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Zonas de arrastre: barra de título de verdad (salvo los 3 px de arriba, que redimensionan).
  if (message == WM_NCHITTEST && InDragZone(hwnd, lparam)) {
    RECT wr;
    GetWindowRect(hwnd, &wr);
    if (IsZoomed(hwnd) || GET_Y_LPARAM(lparam) - wr.top > 3) return HTCAPTION;
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
