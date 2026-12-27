#ifndef RUNNER_ISLAND_WINDOW_H_
#define RUNNER_ISLAND_WINDOW_H_

#include <flutter/encodable_value.h>
#include <flutter_windows.h>
#include <windows.h>
#include <ole2.h>

#include <cstdint>
#include <functional>
#include <vector>

extern "C" {
typedef struct {
  int width;
  int height;
} FlutterDesktopViewControllerProperties;

FLUTTER_EXPORT FlutterDesktopViewControllerRef
FlutterDesktopEngineCreateViewController(
    FlutterDesktopEngineRef engine,
    const FlutterDesktopViewControllerProperties* properties);

FLUTTER_EXPORT FlutterDesktopEngineRef FlutterDesktopEngineForId(
    int64_t engine_id);
}

class IslandDropTarget;

class IslandWindow {
 public:
  using Notify = std::function<void(const char*, flutter::EncodableValue)>;

  IslandWindow(FlutterDesktopEngineRef engine, Notify notify);
  ~IslandWindow();

  bool Create();
  int64_t view_id() const { return view_id_; }
  bool hidden() const { return hidden_; }
  void SetShape(const std::vector<POINT>& points);
  void TakeKeyboard(bool take);
  void SetSize(int width, int height);

 private:
  static LRESULT CALLBACK Proc(HWND hwnd, UINT message, WPARAM wparam,
                               LPARAM lparam);
  LRESULT Handle(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam);
  void Place();
  void Watch();
  bool Blocked();

  FlutterDesktopEngineRef engine_;
  FlutterDesktopViewControllerRef controller_ = nullptr;
  Notify notify_;
  IslandDropTarget* drop_ = nullptr;
  HWND window_ = nullptr;
  HWND content_ = nullptr;
  HWND previous_ = nullptr;
  int64_t view_id_ = -1;
  int width_ = 680;
  int height_ = 460;
  bool typing_ = false;
  bool hidden_ = false;
  std::vector<POINT> shape_;
};

#endif
