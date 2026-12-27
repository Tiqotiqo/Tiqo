#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <windowsx.h>
#include <shellapi.h>

#include "resource.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {
constexpr UINT kTrayMsg = WM_APP + 41;
constexpr UINT kTrayId = 1;
constexpr UINT_PTR kCaptureTimer = 7;
constexpr UINT kCaptureMs = 1500;
constexpr UINT kMenuOpen = 1001;
constexpr UINT kMenuQuit = 1002;
constexpr UINT kMenuAdd = 1003;
constexpr wchar_t kRunKey[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";

std::wstring Wide(const std::string& s) {
  if (s.empty()) return L"";
  const int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), nullptr, 0);
  std::wstring w(n, 0);
  MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), w.data(), n);
  return w;
}

bool BoolArg(const flutter::EncodableValue* args, const char* key) {
  const auto* map = std::get_if<flutter::EncodableMap>(args);
  if (!map) return false;
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) return false;
  const auto* on = std::get_if<bool>(&it->second);
  return on && *on;
}

std::string StrArg(const flutter::EncodableValue* args, const char* key) {
  const auto* map = std::get_if<flutter::EncodableMap>(args);
  if (!map) return "";
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) return "";
  const auto* s = std::get_if<std::string>(&it->second);
  return s ? *s : "";
}

void SetAutostart(bool on) {
  if (!on) {
    RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, L"Tiqo");
    return;
  }
  wchar_t path[MAX_PATH];
  const DWORD n = GetModuleFileNameW(nullptr, path, MAX_PATH);
  if (n == 0 || n >= MAX_PATH) return;
  const std::wstring cmd = L"\"" + std::wstring(path) + L"\" --background";
  RegSetKeyValueW(HKEY_CURRENT_USER, kRunKey, L"Tiqo", REG_SZ, cmd.c_str(), static_cast<DWORD>((cmd.size() + 1) * sizeof(wchar_t)));
}

bool HasAutostart() {
  DWORD size = 0;
  return RegGetValueW(HKEY_CURRENT_USER, kRunKey, L"Tiqo", RRF_RT_REG_SZ, nullptr, nullptr, &size) == ERROR_SUCCESS;
}

bool HiddenRun() { return GetEnvironmentVariableW(L"TIQO_HIDDEN", nullptr, 0) > 0; }

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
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
  view_owner_ = this;
  view_proc_ = reinterpret_cast<WNDPROC>(
      SetWindowLongPtr(view_, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(&FlutterWindow::ViewProc)));

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
    if (!tray_added_ && !HiddenRun() && !IsWindowVisible(GetHandle())) {
      ShowWindow(GetHandle(), SW_SHOWMINNOACTIVE);
    }
    if (!HiddenRun() && wcsstr(GetCommandLineW(), L"--capture") != nullptr) {
      SetTimer(GetHandle(), kCaptureTimer, kCaptureMs, nullptr);
    }
  });
  AddTrayIcon();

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
          FlutterDesktopEngineForId(id), [this](const char* event, flutter::EncodableValue value) {
            if (island_channel_) {
              island_channel_->InvokeMethod(
                  event, std::make_unique<flutter::EncodableValue>(std::move(value)));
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
    if (GetAsyncKeyState(VK_LBUTTON) & 0x8000) {
      ReleaseCapture();
      SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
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
  } else if (method == "background") {
    const auto* on = std::get_if<bool>(call.arguments());
    keep_in_tray_ = on != nullptr && *on;
  } else if (method == "look") {
    SetLook(BoolArg(call.arguments(), "light"));
  } else if (method == "labels") {
    const auto set = [&call](std::wstring& to, const char* key) {
      const std::wstring text = Wide(StrArg(call.arguments(), key));
      if (!text.empty()) to = text;
    };
    set(label_open_, "open");
    set(label_add_, "add");
    set(label_quit_, "quit");
    set(hint_title_, "hintTitle");
    set(hint_body_, "hintBody");
  } else if (method == "autostart") {
    const auto* on = std::get_if<bool>(call.arguments());
    if (on) SetAutostart(*on);
    result->Success(flutter::EncodableValue(HasAutostart()));
    return;
  } else if (method == "notify") {
    if (GetForegroundWindow() != hwnd || !IsWindowVisible(hwnd) || IsIconic(hwnd)) {
      notify_key_ = StrArg(call.arguments(), "key");
      Notify(Wide(StrArg(call.arguments(), "title")), Wide(StrArg(call.arguments(), "body")));
    }
  } else if (method == "unnotify") {
    const auto* key = std::get_if<std::string>(call.arguments());
    if (key != nullptr && *key == notify_key_ && tray_added_) {
      notify_key_.clear();
      NOTIFYICONDATAW nid{};
      nid.cbSize = sizeof(nid);
      nid.hWnd = hwnd;
      nid.uID = kTrayId;
      nid.uFlags = NIF_INFO;
      Shell_NotifyIconW(NIM_MODIFY, &nid);
    }
  } else if (method == "quit") {
    quitting_ = true;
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

void FlutterWindow::OpenCapture() {
  if (island_ && !island_->hidden()) {
    if (island_channel_) island_channel_->InvokeMethod("capture", nullptr);
    return;
  }
  BringToFront();
  if (window_channel_) window_channel_->InvokeMethod("capture", nullptr);
}

void FlutterWindow::AddTrayIcon() {
  if (tray_added_ || HiddenRun() || !GetHandle()) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = GetHandle();
  nid.uID = kTrayId;
  nid.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  nid.uCallbackMessage = kTrayMsg;
  nid.hIcon = static_cast<HICON>(LoadImageW(GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
                                            GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), 0));
  wcscpy_s(nid.szTip, L"Tiqotiqo");
  tray_added_ = Shell_NotifyIconW(NIM_ADD, &nid) != FALSE;
  if (tray_added_) {
    nid.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &nid);
  }
  if (nid.hIcon) DestroyIcon(nid.hIcon);
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_added_) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = GetHandle();
  nid.uID = kTrayId;
  Shell_NotifyIconW(NIM_DELETE, &nid);
  tray_added_ = false;
}

void FlutterWindow::Notify(const std::wstring& title, const std::wstring& body) {
  AddTrayIcon();
  if (!tray_added_) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = GetHandle();
  nid.uID = kTrayId;
  nid.uFlags = NIF_INFO;
  nid.dwInfoFlags = NIIF_USER | NIIF_LARGE_ICON;
  nid.hBalloonIcon = static_cast<HICON>(LoadImageW(GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
                                                   GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON), 0));
  wcsncpy_s(nid.szInfoTitle, title.empty() ? L"Tiqotiqo" : title.c_str(), _TRUNCATE);
  wcsncpy_s(nid.szInfo, body.empty() ? L" " : body.c_str(), _TRUNCATE);
  Shell_NotifyIconW(NIM_MODIFY, &nid);
  if (nid.hBalloonIcon) DestroyIcon(nid.hBalloonIcon);
}

void FlutterWindow::ShowTrayMenu() {
  HWND hwnd = GetHandle();
  HMENU menu = CreatePopupMenu();
  AppendMenuW(menu, MF_STRING, kMenuOpen, label_open_.c_str());
  AppendMenuW(menu, MF_STRING, kMenuAdd, label_add_.c_str());
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kMenuQuit, label_quit_.c_str());
  SetMenuDefaultItem(menu, kMenuOpen, FALSE);
  POINT pt;
  GetCursorPos(&pt);
  SetForegroundWindow(hwnd);
  const UINT cmd = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
  DestroyMenu(menu);
  if (cmd == kMenuOpen) {
    BringToFront();
  } else if (cmd == kMenuAdd) {
    OpenCapture();
  } else if (cmd == kMenuQuit) {
    quitting_ = true;
    PostMessage(hwnd, WM_CLOSE, 0, 0);
  }
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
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
  if (message == WM_NCHITTEST && InDragZone(hwnd, lparam)) {
    RECT wr;
    GetWindowRect(hwnd, &wr);
    if (IsZoomed(hwnd) || GET_Y_LPARAM(lparam) - wr.top > 3) return HTCAPTION;
  }
  if (message == WM_DESTROY) RemoveTrayIcon();
  if (message == WM_TIMER && wparam == kCaptureTimer) {
    KillTimer(hwnd, kCaptureTimer);
    OpenCapture();
    return 0;
  }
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
    case WM_CLOSE:
      if (keep_in_tray_ && !quitting_ && tray_added_) {
        ShowWindow(hwnd, SW_HIDE);
        DWORD seen = 0, size = sizeof(seen);
        if (RegGetValueW(HKEY_CURRENT_USER, L"Software\\Tiqo", L"TrayHint", RRF_RT_REG_DWORD, nullptr, &seen, &size) != ERROR_SUCCESS || !seen) {
          seen = 1;
          RegSetKeyValueW(HKEY_CURRENT_USER, L"Software\\Tiqo", L"TrayHint", REG_DWORD, &seen, sizeof(seen));
          notify_key_.clear();
          Notify(hint_title_, hint_body_);
        }
        return 0;
      }
      break;
    case WM_QUERYENDSESSION:
      quitting_ = true;
      return TRUE;
    case WM_ENDSESSION:
      quitting_ = false;
      if (wparam) DestroyWindow(hwnd);
      return 0;
    case kTrayMsg:
      switch (LOWORD(lparam)) {
        case WM_LBUTTONUP:
        case NIN_SELECT:
        case NIN_KEYSELECT:
        case NIN_BALLOONUSERCLICK:
          BringToFront();
          if (window_channel_ && LOWORD(lparam) == NIN_BALLOONUSERCLICK) {
            window_channel_->InvokeMethod(
                "notifyClick", std::make_unique<flutter::EncodableValue>(flutter::EncodableMap{
                                   {flutter::EncodableValue("key"), flutter::EncodableValue(notify_key_)},
                                   {flutter::EncodableValue("action"), flutter::EncodableValue("open")}}));
          }
          return 0;
        case WM_CONTEXTMENU:
          ShowTrayMenu();
          return 0;
      }
      return 0;
  }
  static const UINT taskbar_created = RegisterWindowMessageW(L"TaskbarCreated");
  static const UINT show_message = RegisterWindowMessageW(kShowMessage);
  if (message == show_message) {
    if (wparam == 1) {
      OpenCapture();
    } else {
      BringToFront();
    }
    return 0;
  }
  if (message == taskbar_created) {
    tray_added_ = false;
    AddTrayIcon();
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
