#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>
#include <vector>

#include "island_window.h"
#include "win32_window.h"

constexpr wchar_t kShowMessage[] = L"TiqotiqoShow";

class FlutterWindow : public Win32Window {
 public:
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void HandleIsland(const flutter::MethodCall<flutter::EncodableValue>& call,
                    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void BringToFront();
  void OpenCapture();
  void HandleWindow(const flutter::MethodCall<flutter::EncodableValue>& call,
                    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  bool InDragZone(HWND hwnd, LPARAM screen_point) const;

  void AddTrayIcon();
  void RemoveTrayIcon();
  void ShowTrayMenu();
  void Notify(const std::wstring& title, const std::wstring& body);
  bool tray_added_ = false;
  bool keep_in_tray_ = false;
  bool quitting_ = false;
  std::string notify_key_;
  std::wstring label_open_ = L"Open Tiqotiqo";
  std::wstring label_add_ = L"Quick add";
  std::wstring label_quit_ = L"Quit";
  std::wstring hint_title_ = L"Tiqotiqo is still in the tray";
  std::wstring hint_body_ = L"Reminders will keep coming. To quit, right-click the tray icon and choose Quit.";
  static LRESULT CALLBACK ViewProc(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam);
  static FlutterWindow* view_owner_;
  static WNDPROC view_proc_;

  std::vector<RECT> drag_zones_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> window_channel_;
  HWND view_ = nullptr;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> island_channel_;
  std::unique_ptr<IslandWindow> island_;

  flutter::DartProject project_;

  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
