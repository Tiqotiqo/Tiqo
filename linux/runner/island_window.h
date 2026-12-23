#ifndef RUNNER_ISLAND_WINDOW_H_
#define RUNNER_ISLAND_WINDOW_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

#include <cstdint>
#include <functional>
#include <vector>

class IslandWindow {
 public:
  using Send = std::function<void(const char*, FlValue*)>;

  IslandWindow(FlEngine* engine, Send send);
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
  static gboolean OnDelete(GtkWidget* widget, GdkEvent* event, gpointer data);
  static gboolean Reopen(gpointer data);
  static void OnDragMotion(GtkWidget* widget, GdkDragContext* context, gint x, gint y, guint time, gpointer data);
  static void OnDragLeave(GtkWidget* widget, GdkDragContext* context, guint time, gpointer data);
  static void OnDragData(GtkWidget* widget, GdkDragContext* context, gint x, gint y, GtkSelectionData* selection,
                         guint info, guint time, gpointer data);
  static gboolean DragGone(gpointer data);
  void KeepDrag();
  void Place();
  void ApplyShape();

  FlEngine* engine_;
  Send send_;
  GtkWindow* window_ = nullptr;
  FlView* view_ = nullptr;
  gulong screen_handler_ = 0;
  guint reopen_ = 0;
  guint drag_gone_ = 0;
  int64_t view_id_ = -1;
  int width_ = 680;
  int height_ = 460;
  bool typing_ = false;
  bool layer_ = false;
  std::vector<int32_t> shape_;
};

#endif
