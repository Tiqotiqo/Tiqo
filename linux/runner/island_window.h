#ifndef RUNNER_ISLAND_WINDOW_H_
#define RUNNER_ISLAND_WINDOW_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

#include <cstdint>
#include <functional>
#include <vector>

class IslandWindow {
 public:
  IslandWindow(FlEngine* engine, std::function<void(const char*, bool)> notify);
  ~IslandWindow();

  static const char* Unsupported();

  bool Create();
  int64_t view_id() const { return view_id_; }
  void SetShape(const std::vector<int32_t>& points);
  void TakeKeyboard(bool take);
  void SetSize(int width, int height);

 private:
  static gboolean OnFocusOut(GtkWidget* widget, GdkEvent* event, gpointer data);
  static void OnScreenChanged(GdkScreen* screen, gpointer data);
  void Place();
  void ApplyShape();

  FlEngine* engine_;
  std::function<void(const char*, bool)> notify_;
  GtkWindow* window_ = nullptr;
  FlView* view_ = nullptr;
  gulong screen_handler_ = 0;
  int64_t view_id_ = -1;
  int width_ = 680;
  int height_ = 460;
  bool typing_ = false;
  bool layer_ = false;
  std::vector<int32_t> shape_;
};

#endif
