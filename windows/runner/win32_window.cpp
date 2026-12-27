#include "win32_window.h"

#include <dwmapi.h>
#include <windowsx.h>
#include <flutter_windows.h>

#include "resource.h"

namespace {
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

constexpr const wchar_t kLookKey[] = L"Software\\Tiqo";
constexpr const wchar_t kLookValue[] = L"Light";

constexpr int kMinWidth = 400;
constexpr int kMinHeight = 480;

static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

int Scale(int source, double scale_factor) {
  return static_cast<int>(source * scale_factor);
}

void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

}  // namespace

class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  const wchar_t* GetWindowClass();

  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

namespace {
constexpr wchar_t kPlacementKey[] = L"Software\\Tiqo";
constexpr wchar_t kPlacementValue[] = L"WindowPlacement";

bool IsHiddenRun() { return GetEnvironmentVariableW(L"TIQO_HIDDEN", nullptr, 0) > 0; }

void SavePlacement(HWND hwnd) {
  if (IsHiddenRun() || !hwnd) return;
  WINDOWPLACEMENT wp{};
  wp.length = sizeof(wp);
  if (!GetWindowPlacement(hwnd, &wp)) return;
  if (wp.showCmd == SW_SHOWMINIMIZED || wp.showCmd == SW_MINIMIZE) {
    wp.showCmd = (wp.flags & WPF_RESTORETOMAXIMIZED) ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL;
  }
  RegSetKeyValueW(HKEY_CURRENT_USER, kPlacementKey, kPlacementValue, REG_BINARY, &wp, sizeof(wp));
}

bool RestorePlacement(HWND hwnd) {
  if (IsHiddenRun()) return false;
  WINDOWPLACEMENT wp{};
  DWORD size = sizeof(wp);
  if (RegGetValueW(HKEY_CURRENT_USER, kPlacementKey, kPlacementValue, RRF_RT_REG_BINARY, nullptr, &wp, &size) != ERROR_SUCCESS ||
      size != sizeof(wp) || wp.length != sizeof(wp)) {
    return false;
  }
  if (!MonitorFromRect(&wp.rcNormalPosition, MONITOR_DEFAULTTONULL)) return false;
  const LONG w = wp.rcNormalPosition.right - wp.rcNormalPosition.left;
  const LONG h = wp.rcNormalPosition.bottom - wp.rcNormalPosition.top;
  if (w < 400 || h < 300) return false;
  if (wp.showCmd != SW_SHOWMAXIMIZED) wp.showCmd = SW_SHOWNORMAL;
  wp.flags = 0;
  return SetWindowPlacement(hwnd, &wp) != FALSE;
}

void RestorePlacementHidden(HWND hwnd) {
  WINDOWPLACEMENT wp{};
  DWORD size = sizeof(wp);
  if (RegGetValueW(HKEY_CURRENT_USER, kPlacementKey, kPlacementValue, RRF_RT_REG_BINARY, nullptr, &wp, &size) != ERROR_SUCCESS ||
      size != sizeof(wp) || wp.length != sizeof(wp) || !MonitorFromRect(&wp.rcNormalPosition, MONITOR_DEFAULTTONULL)) {
    return;
  }
  wp.showCmd = SW_HIDE;
  wp.flags = 0;
  SetWindowPlacement(hwnd, &wp);
}

}  // namespace

bool Win32Window::Create(const std::wstring& title,
                         const Point& origin,
                         const Size& size) {
  Destroy();

  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();

  const POINT target_point = {static_cast<LONG>(origin.x),
                              static_cast<LONG>(origin.y)};
  HMONITOR monitor = MonitorFromPoint(target_point, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  double scale_factor = dpi / 96.0;

  HWND window = CreateWindow(
      window_class, title.c_str(), WS_OVERLAPPEDWINDOW,
      Scale(origin.x, scale_factor), Scale(origin.y, scale_factor),
      Scale(size.width, scale_factor), Scale(size.height, scale_factor),
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  UpdateTheme(window);

  return OnCreate();
}

bool Win32Window::Show() {
  const bool hidden = GetEnvironmentVariableW(L"TIQO_HIDDEN", nullptr, 0) > 0;
  if (hidden) {
    SetWindowPos(window_handle_, nullptr, -6000, 0, 0, 0,
                 SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
  }
  if (!hidden && wcsstr(GetCommandLineW(), L"--background") != nullptr) {
    RestorePlacementHidden(window_handle_);
    return true;
  }
  if (!hidden && RestorePlacement(window_handle_)) return true;
  return ShowWindow(window_handle_, hidden ? SW_SHOWNOACTIVATE : SW_SHOWNORMAL);
}

LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_DESTROY:
      SavePlacement(hwnd);
      window_handle_ = nullptr;
      Destroy();
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_GETMINMAXINFO: {
      const double scale = FlutterDesktopGetDpiForHWND(hwnd) / 96.0;
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      info->ptMinTrackSize.x = Scale(kMinWidth, scale);
      info->ptMinTrackSize.y = Scale(kMinHeight, scale);
      return 0;
    }

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
                   newHeight, SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_SIZE: {
      RECT rect = GetClientArea();
      if (child_content_ != nullptr) {
        MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left,
                   rect.bottom - rect.top, TRUE);
      }
      return 0;
    }

    case WM_NCHITTEST: {
      if ((GetWindowLongPtr(hwnd, GWL_STYLE) & WS_CAPTION) == 0) {
        LRESULT hit = DefWindowProc(hwnd, message, wparam, lparam);
        if (hit == HTTOP || hit == HTTOPLEFT || hit == HTTOPRIGHT) {
          if (IsZoomed(hwnd)) return HTCLIENT;
          RECT wr;
          GetWindowRect(hwnd, &wr);
          const int y = GET_Y_LPARAM(lparam);
          if (y - wr.top > 3) {
            return hit == HTTOP ? HTCLIENT : (hit == HTTOPLEFT ? HTLEFT : HTRIGHT);
          }
        }
        return hit;
      }
      break;
    }

    case WM_ACTIVATE:
      if (child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_DWMCOLORIZATIONCOLORCHANGED:
      UpdateTheme(hwnd);
      return 0;

    case WM_NCCALCSIZE: {
      if (wparam == TRUE &&
          (GetWindowLongPtr(hwnd, GWL_STYLE) & WS_CAPTION) == 0) {
        auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
        const LONG top = params->rgrc[0].top;
        DefWindowProc(hwnd, message, wparam, lparam);
        params->rgrc[0].top = top;
        if (IsZoomed(hwnd)) {
          MONITORINFO mi{sizeof(mi)};
          if (GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &mi)) {
            params->rgrc[0].top = mi.rcWork.top;
          } else {
            const UINT dpi = FlutterDesktopGetDpiForHWND(hwnd);
            params->rgrc[0].top += GetSystemMetricsForDpi(SM_CYFRAME, dpi) +
                                   GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
          }
        }
        return 0;
      }
      break;
    }
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::Destroy() {
  OnDestroy();

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
  RECT frame = GetClientArea();

  MoveWindow(content, frame.left, frame.top, frame.right - frame.left,
             frame.bottom - frame.top, true);

  SetFocus(child_content_);
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

void Win32Window::SetLook(bool light) {
  DWORD value = light ? 1 : 0;
  if (!IsHiddenRun()) RegSetKeyValueW(HKEY_CURRENT_USER, kLookKey, kLookValue, REG_DWORD, &value, sizeof(value));
  if (window_handle_) UpdateTheme(window_handle_);
}

bool Win32Window::OnCreate() {
  return true;
}

void Win32Window::OnDestroy() {
}

void Win32Window::UpdateTheme(HWND const window) {
  DWORD light = 0;
  DWORD size = sizeof(light);
  if (RegGetValueW(HKEY_CURRENT_USER, kLookKey, kLookValue, RRF_RT_REG_DWORD, nullptr, &light, &size) != ERROR_SUCCESS) {
    light = 0;
  }
  BOOL enable_dark_mode = light ? FALSE : TRUE;
  DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE,
                        &enable_dark_mode, sizeof(enable_dark_mode));
  COLORREF border = light ? RGB(208, 208, 214) : RGB(6, 6, 7);
  DwmSetWindowAttribute(window, 34, &border, sizeof(border));
}
