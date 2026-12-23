#include "island_window.h"

#include <cairo.h>
#include <gdk/gdk.h>
#ifdef GDK_WINDOWING_WAYLAND
#include <gdk/gdkwayland.h>
#endif
#ifdef HAVE_LAYER_SHELL
#include <gtk-layer-shell/gtk-layer-shell.h>
#endif

namespace {
bool OnWayland() {
#ifdef GDK_WINDOWING_WAYLAND
  return GDK_IS_WAYLAND_DISPLAY(gdk_display_get_default());
#else
  return false;
#endif
}

bool LayerShellAvailable() {
#ifdef HAVE_LAYER_SHELL
  return OnWayland() && gtk_layer_is_supported();
#else
  return false;
#endif
}

}  // namespace

const char* IslandWindow::Unsupported() {
  if (g_getenv("TIQO_HIDDEN") != nullptr) return "hidden run";
  if (OnWayland() && !LayerShellAvailable()) {
    return "Este escritorio Wayland no deja poner ventanas fijas encima (falta wlr-layer-shell; GNOME no lo tiene).";
  }
  return nullptr;
}

IslandWindow::IslandWindow(FlEngine* engine, Send send) : engine_(engine), send_(std::move(send)) {}

IslandWindow::~IslandWindow() {
  if (reopen_ != 0) g_source_remove(reopen_);
  KeepDrag();
  if (window_ != nullptr) {
    GdkScreen* screen = gtk_widget_get_screen(GTK_WIDGET(window_));
    if (screen_handler_ != 0) g_signal_handler_disconnect(screen, screen_handler_);
    gtk_widget_destroy(GTK_WIDGET(window_));
    window_ = nullptr;
    view_ = nullptr;
  }
}

bool IslandWindow::Create() {
  if (Unsupported() != nullptr || engine_ == nullptr) return false;

  window_ = GTK_WINDOW(gtk_window_new(GTK_WINDOW_TOPLEVEL));
  gtk_window_set_title(window_, "Tiqo Island");
  gtk_window_set_decorated(window_, FALSE);
  gtk_window_set_resizable(window_, FALSE);
  gtk_window_set_skip_taskbar_hint(window_, TRUE);
  gtk_window_set_skip_pager_hint(window_, TRUE);
  gtk_window_set_accept_focus(window_, FALSE);
  gtk_window_set_focus_on_map(window_, FALSE);
  gtk_window_set_default_size(window_, width_, height_);
  gtk_widget_set_size_request(GTK_WIDGET(window_), width_, height_);

  GdkScreen* screen = gtk_widget_get_screen(GTK_WIDGET(window_));
  GdkVisual* rgba = gdk_screen_get_rgba_visual(screen);
  if (rgba != nullptr) gtk_widget_set_visual(GTK_WIDGET(window_), rgba);
  gtk_widget_set_app_paintable(GTK_WIDGET(window_), TRUE);

#ifdef HAVE_LAYER_SHELL
  if (LayerShellAvailable()) {
    layer_ = true;
    gtk_layer_init_for_window(window_);
    gtk_layer_set_namespace(window_, "tiqo-island");
    gtk_layer_set_layer(window_, GTK_LAYER_SHELL_LAYER_TOP);
    gtk_layer_set_anchor(window_, GTK_LAYER_SHELL_EDGE_TOP, TRUE);
    gtk_layer_set_exclusive_zone(window_, -1);  // No aparta los paneles ni las ventanas.
    gtk_layer_set_keyboard_mode(window_, GTK_LAYER_SHELL_KEYBOARD_MODE_NONE);
  }
#endif
  if (!layer_) {
    gtk_window_set_type_hint(window_, GDK_WINDOW_TYPE_HINT_DOCK);
    gtk_window_set_keep_above(window_, TRUE);
    gtk_window_stick(window_);
  }

  view_ = fl_view_new_for_engine(engine_);
  if (view_ == nullptr) return false;
  GdkRGBA clear = {0, 0, 0, 0};
  fl_view_set_background_color(view_, &clear);
  gtk_widget_show(GTK_WIDGET(view_));
  gtk_container_add(GTK_CONTAINER(window_), GTK_WIDGET(view_));
  view_id_ = fl_view_get_id(view_);

  gtk_drag_dest_set(GTK_WIDGET(view_), GTK_DEST_DEFAULT_ALL, nullptr, 0, GDK_ACTION_COPY);
  gtk_drag_dest_add_uri_targets(GTK_WIDGET(view_));
  gtk_drag_dest_add_text_targets(GTK_WIDGET(view_));
  g_signal_connect(view_, "drag-motion", G_CALLBACK(OnDragMotion), this);
  g_signal_connect(view_, "drag-leave", G_CALLBACK(OnDragLeave), this);
  g_signal_connect(view_, "drag-data-received", G_CALLBACK(OnDragData), this);

  g_signal_connect(window_, "delete-event", G_CALLBACK(OnDelete), this);
  g_signal_connect(window_, "focus-out-event", G_CALLBACK(OnFocusOut), this);
  screen_handler_ = g_signal_connect(screen, "monitors-changed", G_CALLBACK(OnScreenChanged), this);

  gtk_widget_realize(GTK_WIDGET(window_));
  ApplyShape();  // Sin forma todavía: no coge ningún clic hasta que Dart diga dónde está la isla.
  Place();
  gtk_widget_show(GTK_WIDGET(window_));
  return true;
}

gboolean IslandWindow::OnFocusOut(GtkWidget*, GdkEvent*, gpointer data) {
  auto* self = static_cast<IslandWindow*>(data);
  if (self->typing_) {
    self->TakeKeyboard(false);
    if (self->send_) self->send_("typing", fl_value_new_bool(FALSE));
  }
  return FALSE;
}

gboolean IslandWindow::OnDelete(GtkWidget*, GdkEvent*, gpointer data) {
  auto* self = static_cast<IslandWindow*>(data);
  if (self->reopen_ == 0) self->reopen_ = g_timeout_add(400, Reopen, self);
  return TRUE;
}

gboolean IslandWindow::Reopen(gpointer data) {
  auto* self = static_cast<IslandWindow*>(data);
  self->reopen_ = 0;
  gtk_widget_hide(GTK_WIDGET(self->window_));
  gtk_widget_show(GTK_WIDGET(self->window_));
  self->ApplyShape();
  self->Place();
  return G_SOURCE_REMOVE;
}

void IslandWindow::KeepDrag() {
  if (drag_gone_ != 0) g_source_remove(drag_gone_);
  drag_gone_ = 0;
}

void IslandWindow::OnDragMotion(GtkWidget*, GdkDragContext*, gint x, gint y, guint, gpointer data) {
  auto* self = static_cast<IslandWindow*>(data);
  self->KeepDrag();
  if (!self->send_) return;
  const int32_t at[] = {x, y};
  self->send_("drag", fl_value_new_int32_list(at, 2));
}

void IslandWindow::OnDragLeave(GtkWidget*, GdkDragContext*, guint, gpointer data) {
  auto* self = static_cast<IslandWindow*>(data);
  self->KeepDrag();
  self->drag_gone_ = g_timeout_add(250, DragGone, self);
}

gboolean IslandWindow::DragGone(gpointer data) {
  auto* self = static_cast<IslandWindow*>(data);
  self->drag_gone_ = 0;
  if (self->send_) self->send_("drag", fl_value_new_null());
  return G_SOURCE_REMOVE;
}

void IslandWindow::OnDragData(GtkWidget*, GdkDragContext*, gint x, gint y, GtkSelectionData* selection, guint, guint,
                              gpointer data) {
  auto* self = static_cast<IslandWindow*>(data);
  self->KeepDrag();
  if (!self->send_) return;
  FlValue* args = fl_value_new_map();
  FlValue* files = fl_value_new_list();
  g_auto(GStrv) uris = gtk_selection_data_get_uris(selection);
  for (gchar** uri = uris; uri != nullptr && *uri != nullptr; uri++) {
    g_autofree gchar* path = g_filename_from_uri(*uri, nullptr, nullptr);
    if (path != nullptr) {
      fl_value_append_take(files, fl_value_new_string(path));
    } else if (uris[1] == nullptr) {
      fl_value_set_string_take(args, "text", fl_value_new_string(*uri));
    }
  }
  if (uris == nullptr) {
    g_autofree guchar* text = gtk_selection_data_get_text(selection);
    if (text != nullptr) {
      fl_value_set_string_take(args, "text", fl_value_new_string(reinterpret_cast<const gchar*>(text)));
    }
  }
  fl_value_set_string_take(args, "files", files);
  fl_value_set_string_take(args, "x", fl_value_new_float(x));
  fl_value_set_string_take(args, "y", fl_value_new_float(y));
  self->send_("drop", args);
}

void IslandWindow::OnScreenChanged(GdkScreen*, gpointer data) { static_cast<IslandWindow*>(data)->Place(); }

void IslandWindow::Place() {
  if (window_ == nullptr) return;
  gtk_window_resize(window_, width_, height_);
  gtk_widget_set_size_request(GTK_WIDGET(window_), width_, height_);
  if (layer_) return;  // Wayland: la ancla arriba ya la centra el compositor.
  GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(window_));
  GdkMonitor* monitor = gdk_display_get_primary_monitor(display);
  if (monitor == nullptr) monitor = gdk_display_get_monitor(display, 0);
  if (monitor == nullptr) return;
  GdkRectangle area;
  gdk_monitor_get_geometry(monitor, &area);
  GdkRectangle work;
  gdk_monitor_get_workarea(monitor, &work);
  const int top = work.y > area.y ? work.y : area.y;
  gtk_window_move(window_, area.x + (area.width - width_) / 2, top);
}

void IslandWindow::SetSize(int width, int height) {
  if (width < 1 || height < 1) return;
  if (width == width_ && height == height_) return;
  width_ = width;
  height_ = height;
  Place();
}

void IslandWindow::SetShape(const std::vector<int32_t>& points) {
  shape_ = points;
  ApplyShape();
}

void IslandWindow::ApplyShape() {
  if (window_ == nullptr) return;
  GdkWindow* gdk = gtk_widget_get_window(GTK_WIDGET(window_));
  if (gdk == nullptr) return;
  const int scale = gtk_widget_get_scale_factor(GTK_WIDGET(window_));
  cairo_region_t* region = nullptr;
  if (shape_.size() >= 6) {
    cairo_surface_t* mask = cairo_image_surface_create(CAIRO_FORMAT_A1, width_, height_);
    cairo_t* cr = cairo_create(mask);
    cairo_set_antialias(cr, CAIRO_ANTIALIAS_NONE);
    cairo_set_fill_rule(cr, CAIRO_FILL_RULE_WINDING);
    for (size_t i = 0; i + 1 < shape_.size(); i += 2) {
      const double x = static_cast<double>(shape_[i]) / scale;
      const double y = static_cast<double>(shape_[i + 1]) / scale;
      if (i == 0) {
        cairo_move_to(cr, x, y);
      } else {
        cairo_line_to(cr, x, y);
      }
    }
    cairo_close_path(cr);
    cairo_fill(cr);
    cairo_destroy(cr);
    region = gdk_cairo_region_create_from_surface(mask);
    cairo_surface_destroy(mask);
  } else {
    region = cairo_region_create();
  }
  gtk_widget_input_shape_combine_region(GTK_WIDGET(window_), region);
  cairo_region_destroy(region);
}

void IslandWindow::TakeKeyboard(bool take) {
  if (window_ == nullptr || take == typing_) return;
  typing_ = take;
#ifdef HAVE_LAYER_SHELL
  if (layer_) {
    gtk_layer_set_keyboard_mode(window_, take ? GTK_LAYER_SHELL_KEYBOARD_MODE_ON_DEMAND
                                              : GTK_LAYER_SHELL_KEYBOARD_MODE_NONE);
  }
#endif
  gtk_window_set_accept_focus(window_, take);
  if (take) {
    gtk_window_present(window_);
    gtk_widget_grab_focus(GTK_WIDGET(view_));
  }
}
