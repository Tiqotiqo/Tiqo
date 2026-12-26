#include "my_application.h"

#include <dlfcn.h>
#include <flutter_linux/flutter_linux.h>
#include <gdk/gdkkeysyms.h>
#include <glib/gstdio.h>

#include <cstring>
#include <memory>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "glass.h"
#include "island_window.h"
#include "splash.h"

namespace {
constexpr char kTitle[] = "Tiqotiqo";

typedef void* (*IndicatorNewFn)(const gchar*, const gchar*, int);
typedef void (*IndicatorSetStatusFn)(void*, int);
typedef void (*IndicatorSetMenuFn)(void*, GtkMenu*);
typedef void (*IndicatorSetTitleFn)(void*, const gchar*);
typedef void (*IndicatorSetTargetFn)(void*, GtkWidget*);
constexpr int kCategoryApplicationStatus = 0;
constexpr int kStatusActive = 1;

}  // namespace

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;

  GtkWindow* window;
  FlView* view;
  GtkWidget* splash;
  gchar* color;
  int corner;                  // Radio de las esquinas ahora mismo; 0 si van rectas.
  GFileMonitor* zone;
  FlMethodChannel* window_channel;
  FlMethodChannel* island_channel;
  IslandWindow* island;
  GdkEventButton* last_press;  // Último clic en la ventana: lo necesita el arrastre de ventana.
  gboolean start_hidden;       // --background: arranque con la sesión, sin ventana.
  gboolean keep_in_tray;
  gboolean quitting;
  gboolean capture;            // --capture: abrir para apuntar algo.
  gboolean maximized;
  guint tray_watch;
  void* indicator;
  GtkWidget* tray_open;
  GtkWidget* tray_add;
  GtkWidget* tray_quit;
  GHashTable* labels;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static const gchar* label(MyApplication* self, const gchar* key, const gchar* fallback) {
  const gchar* text =
      self->labels != nullptr ? static_cast<const gchar*>(g_hash_table_lookup(self->labels, key)) : nullptr;
  return text != nullptr ? text : fallback;
}

static gchar* exe_path() { return g_file_read_link("/proc/self/exe", nullptr); }

static gchar* bundled_icon_path() {
  g_autofree gchar* exe = exe_path();
  if (exe == nullptr) return nullptr;
  g_autofree gchar* dir = g_path_get_dirname(exe);
  gchar* icon = g_build_filename(dir, "data", "flutter_assets", "assets", "brand", "icon.png", nullptr);
  if (g_file_test(icon, G_FILE_TEST_EXISTS)) return icon;
  g_free(icon);
  return nullptr;
}

static gchar* config_file(const gchar* name) {
  return g_build_filename(g_get_user_config_dir(), APPLICATION_ID, name, nullptr);
}

static gchar* window_state_file() { return config_file("window.ini"); }

static GKeyFile* load_window_state() {
  GKeyFile* keys = g_key_file_new();
  g_autofree gchar* path = window_state_file();
  g_key_file_load_from_file(keys, path, G_KEY_FILE_NONE, nullptr);
  return keys;
}

static void store_window_state(GKeyFile* keys) {
  g_autofree gchar* path = window_state_file();
  g_autofree gchar* dir = g_path_get_dirname(path);
  g_mkdir_with_parents(dir, 0700);
  g_key_file_save_to_file(keys, path, nullptr);
}

static void remember_window(MyApplication* self) {
  if (self->window == nullptr || g_getenv("TIQO_HIDDEN") != nullptr) return;
  if (!gtk_widget_get_visible(GTK_WIDGET(self->window))) return;
  g_autoptr(GKeyFile) keys = load_window_state();
  g_key_file_set_boolean(keys, "window", "maximized", self->maximized);
  if (!self->maximized) {
    int width = 0;
    int height = 0;
    gtk_window_get_size(self->window, &width, &height);
    g_key_file_set_integer(keys, "window", "width", width);
    g_key_file_set_integer(keys, "window", "height", height);
  }
  store_window_state(keys);
}

static void apply_look(MyApplication* self, const gchar* color, gboolean light) {
  GdkRGBA rgba;
  if (self->view == nullptr || !gdk_rgba_parse(&rgba, color)) return;
  if (color != self->color) {
    g_free(self->color);
    self->color = g_strdup(color);
  }
  if (glass_supported(GTK_WIDGET(self->window))) rgba.alpha = 0;
  fl_view_set_background_color(self->view, &rgba);
  frame_color(color);
  g_object_set(gtk_settings_get_default(), "gtk-application-prefer-dark-theme", !light, nullptr);
}

static gboolean set_glass(MyApplication* self, gboolean on) {
  GtkWidget* window = GTK_WIDGET(self->window);
  if (!glass_supported(window)) return FALSE;
  glass_set(window, GTK_WIDGET(self->view), on);
  return TRUE;
}

static gchar* autostart_file() {
  g_autofree gchar* name = g_strconcat(APPLICATION_ID, ".desktop", nullptr);
  return g_build_filename(g_get_user_config_dir(), "autostart", name, nullptr);
}

static gboolean has_autostart() {
  g_autofree gchar* path = autostart_file();
  return g_file_test(path, G_FILE_TEST_EXISTS);
}

static gchar* launch_path(gboolean* packed) {
  gchar* exe = exe_path();
  const gchar* image = g_getenv("APPIMAGE");
  const gchar* mounted = g_getenv("APPDIR");
  *packed = exe != nullptr && image != nullptr && *image && mounted != nullptr && *mounted && g_str_has_prefix(exe, mounted);
  if (!*packed) return exe;
  g_free(exe);
  return g_strdup(image);
}

static gchar* desktop_quote(const gchar* path) {
  GString* out = g_string_new("\"");
  for (const gchar* c = path; *c; c++) {
    if (*c == '"' || *c == '`' || *c == '$' || *c == '\\') g_string_append(out, "\\\\");
    if (*c == '%') g_string_append_c(out, '%');
    g_string_append_c(out, *c);
    if (*c == '\\') g_string_append_c(out, '\\');
  }
  g_string_append_c(out, '"');
  return g_string_free(out, FALSE);
}

static void set_autostart(gboolean on) {
  g_autofree gchar* path = autostart_file();
  if (!on) {
    g_remove(path);
    return;
  }
  gboolean packed = FALSE;
  g_autofree gchar* exe = launch_path(&packed);
  if (exe == nullptr) return;
  g_autofree gchar* dir = g_path_get_dirname(path);
  g_mkdir_with_parents(dir, 0700);
  g_autofree gchar* icon = packed ? nullptr : bundled_icon_path();
  g_autofree gchar* quoted = desktop_quote(exe);
  g_autofree gchar* text = g_strdup_printf(
      "[Desktop Entry]\n"
      "Type=Application\n"
      "Name=%s\n"
      "Comment=Tasks, calendar, habits and Focus\n"
      "Comment[es]=Tareas, calendario, hábitos y Focus\n"
      "Exec=%s --background\n"
      "Icon=%s\n"
      "Terminal=false\n"
      "X-GNOME-Autostart-enabled=true\n",
      kTitle, quoted, icon != nullptr ? icon : APPLICATION_ID);
  g_file_set_contents(path, text, -1, nullptr);
}

static gboolean window_in_front(MyApplication* self) {
  if (self->window == nullptr || !gtk_widget_get_visible(GTK_WIDGET(self->window))) return FALSE;
  GdkWindow* gdk = gtk_widget_get_window(GTK_WIDGET(self->window));
  if (gdk != nullptr && (gdk_window_get_state(gdk) & GDK_WINDOW_STATE_ICONIFIED)) return FALSE;
  return gtk_window_is_active(self->window);
}

static void bring_to_front(MyApplication* self) {
  if (self->window == nullptr) return;
  gtk_widget_show(GTK_WIDGET(self->window));
  gtk_window_deiconify(self->window);
  gtk_window_present(self->window);
}

static void quit_app(MyApplication* self) {
  self->quitting = TRUE;
  remember_window(self);
  g_application_quit(G_APPLICATION(self));
}

static void notify(MyApplication* self, const gchar* title, const gchar* body, const gchar* key = nullptr,
                   gboolean actions = FALSE) {
  g_autoptr(GNotification) n = g_notification_new(title != nullptr && *title ? title : kTitle);
  if (body != nullptr && *body) g_notification_set_body(n, body);
  g_autofree gchar* icon_path = bundled_icon_path();
  if (icon_path != nullptr) {
    g_autoptr(GFile) file = g_file_new_for_path(icon_path);
    g_autoptr(GIcon) icon = g_file_icon_new(file);
    g_notification_set_icon(n, icon);
  }
  const gchar* id = key != nullptr && *key ? key : "aviso";
  g_notification_set_default_action_and_target_value(n, "app.notify-click", g_variant_new_string(id));
  if (actions && key != nullptr && *key) {
    g_notification_add_button_with_target_value(n, label(self, "done", "Done"), "app.notify-done", g_variant_new_string(key));
    g_notification_add_button_with_target_value(n, label(self, "snooze", "Snooze 15 min"), "app.notify-snooze", g_variant_new_string(key));
  }
  g_notification_set_priority(n, G_NOTIFICATION_PRIORITY_HIGH);
  g_application_send_notification(G_APPLICATION(self), id, n);
}

static gboolean tray_host_present() {
  g_autoptr(GDBusConnection) bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus == nullptr) return FALSE;
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner",
      g_variant_new("(s)", "org.kde.StatusNotifierWatcher"), G_VARIANT_TYPE("(b)"),
      G_DBUS_CALL_FLAGS_NONE, 500, nullptr, nullptr);
  if (reply == nullptr) return FALSE;
  gboolean owned = FALSE;
  g_variant_get(reply, "(b)", &owned);
  return owned;
}

static void tray_open_cb(GtkMenuItem*, gpointer user_data) { bring_to_front(MY_APPLICATION(user_data)); }

static void open_capture(MyApplication* self);

static void tray_add_cb(GtkMenuItem*, gpointer user_data) { open_capture(MY_APPLICATION(user_data)); }

static void tray_quit_cb(GtkMenuItem*, gpointer user_data) { quit_app(MY_APPLICATION(user_data)); }

static void add_tray_icon(MyApplication* self) {
  if (self->indicator != nullptr || g_getenv("TIQO_HIDDEN") != nullptr) return;
  if (!tray_host_present()) return;
  void* lib = dlopen("libayatana-appindicator3.so.1", RTLD_LAZY);
  if (lib == nullptr) lib = dlopen("libappindicator3.so.1", RTLD_LAZY);
  if (lib == nullptr) return;
  auto indicator_new = reinterpret_cast<IndicatorNewFn>(dlsym(lib, "app_indicator_new"));
  auto set_status = reinterpret_cast<IndicatorSetStatusFn>(dlsym(lib, "app_indicator_set_status"));
  auto set_menu = reinterpret_cast<IndicatorSetMenuFn>(dlsym(lib, "app_indicator_set_menu"));
  auto set_title = reinterpret_cast<IndicatorSetTitleFn>(dlsym(lib, "app_indicator_set_title"));
  auto set_target =
      reinterpret_cast<IndicatorSetTargetFn>(dlsym(lib, "app_indicator_set_secondary_activate_target"));
  if (indicator_new == nullptr || set_status == nullptr || set_menu == nullptr) return;

  g_autofree gchar* icon = bundled_icon_path();
  self->indicator = indicator_new(APPLICATION_ID, icon != nullptr ? icon : "appointment-soon",
                                  kCategoryApplicationStatus);
  if (self->indicator == nullptr) return;
  if (set_title != nullptr) set_title(self->indicator, kTitle);

  GtkWidget* menu = gtk_menu_new();
  GtkWidget* open = gtk_menu_item_new_with_label(label(self, "open", "Open Tiqotiqo"));
  GtkWidget* add = gtk_menu_item_new_with_label(label(self, "add", "Quick add"));
  GtkWidget* quit = gtk_menu_item_new_with_label(label(self, "quit", "Quit"));
  self->tray_open = open;
  self->tray_add = add;
  self->tray_quit = quit;
  g_signal_connect(open, "activate", G_CALLBACK(tray_open_cb), self);
  g_signal_connect(add, "activate", G_CALLBACK(tray_add_cb), self);
  g_signal_connect(quit, "activate", G_CALLBACK(tray_quit_cb), self);
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), open);
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), add);
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), gtk_separator_menu_item_new());
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), quit);
  gtk_widget_show_all(menu);
  set_menu(self->indicator, GTK_MENU(menu));
  if (set_target != nullptr) set_target(self->indicator, open);
  set_status(self->indicator, kStatusActive);
}

static void start_drag(MyApplication* self) {
  GdkEventButton* press = self->last_press;
  if (press == nullptr || self->window == nullptr) return;
  GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(self->window));
  GdkDevice* pointer = gdk_seat_get_pointer(gdk_display_get_default_seat(display));
  GdkModifierType mask = static_cast<GdkModifierType>(0);
  gdk_device_get_state(pointer, gtk_widget_get_window(GTK_WIDGET(self->window)), nullptr, &mask);
  if ((mask & GDK_BUTTON1_MASK) == 0) return;
  GdkEvent* release = gdk_event_copy(reinterpret_cast<GdkEvent*>(press));
  release->type = GDK_BUTTON_RELEASE;
  gtk_main_do_event(release);
  gdk_event_free(release);
  gtk_window_begin_move_drag(self->window, static_cast<gint>(press->button), static_cast<gint>(press->x_root),
                             static_cast<gint>(press->y_root), press->time);
}

static void tray_host_cb(GDBusConnection*, const gchar*, const gchar*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (self->keep_in_tray || self->start_hidden) add_tray_icon(self);
}

static const gchar* string_arg(FlValue* args, const gchar* key) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) return "";
  FlValue* v = fl_value_lookup_string(args, key);
  return v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_STRING ? fl_value_get_string(v) : "";
}

static void set_labels(MyApplication* self, FlValue* args) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) return;
  if (self->labels == nullptr) self->labels = g_hash_table_new_full(g_str_hash, g_str_equal, g_free, g_free);
  for (const gchar* key : {"open", "add", "quit", "done", "snooze", "hintTitle", "hintBody"}) {
    const gchar* text = string_arg(args, key);
    if (*text) g_hash_table_insert(self->labels, g_strdup(key), g_strdup(text));
  }
  if (self->tray_open != nullptr)
    gtk_menu_item_set_label(GTK_MENU_ITEM(self->tray_open), label(self, "open", "Open Tiqotiqo"));
  if (self->tray_add != nullptr) gtk_menu_item_set_label(GTK_MENU_ITEM(self->tray_add), label(self, "add", "Quick add"));
  if (self->tray_quit != nullptr) gtk_menu_item_set_label(GTK_MENU_ITEM(self->tray_quit), label(self, "quit", "Quit"));
}

static void window_method_cb(FlMethodChannel*, FlMethodCall* call, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  g_autoptr(FlValue) result = nullptr;
  gboolean known = TRUE;

  if (self->window == nullptr) {
  } else if (strcmp(method, "zones") == 0) {
  } else if (strcmp(method, "drag") == 0) {
    start_drag(self);
  } else if (strcmp(method, "minimize") == 0) {
    gtk_window_iconify(self->window);
  } else if (strcmp(method, "maximize") == 0) {
    if (gtk_window_is_maximized(self->window)) {
      gtk_window_unmaximize(self->window);
    } else {
      gtk_window_maximize(self->window);
    }
  } else if (strcmp(method, "isMaximized") == 0) {
    result = fl_value_new_bool(gtk_window_is_maximized(self->window));
  } else if (strcmp(method, "close") == 0) {
    gtk_window_close(self->window);
  } else if (strcmp(method, "background") == 0) {
    self->keep_in_tray = args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL && fl_value_get_bool(args);
    if (self->keep_in_tray) add_tray_icon(self);
  } else if (strcmp(method, "look") == 0) {
    const gchar* color = string_arg(args, "color");
    FlValue* light = args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP
                         ? fl_value_lookup_string(args, "light")
                         : nullptr;
    const gboolean on = light != nullptr && fl_value_get_type(light) == FL_VALUE_TYPE_BOOL && fl_value_get_bool(light);
    if (*color) {
      apply_look(self, color, on);
      if (g_getenv("TIQO_HIDDEN") == nullptr) {
        g_autoptr(GKeyFile) keys = load_window_state();
        g_key_file_set_string(keys, "look", "color", color);
        g_key_file_set_boolean(keys, "look", "light", on);
        store_window_state(keys);
      }
    }
  } else if (strcmp(method, "glass") == 0) {
    result = fl_value_new_bool(set_glass(
        self, args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL && fl_value_get_bool(args)));
  } else if (strcmp(method, "corners") == 0) {
    result = fl_value_new_float(self->corner);
  } else if (strcmp(method, "still") == 0) {
    const gboolean still = args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL && fl_value_get_bool(args);
    g_autoptr(GKeyFile) keys = load_window_state();
    if (g_key_file_get_boolean(keys, "look", "still", nullptr) != still && g_getenv("TIQO_HIDDEN") == nullptr) {
      g_key_file_set_boolean(keys, "look", "still", still);
      store_window_state(keys);
    }
  } else if (strcmp(method, "labels") == 0) {
    set_labels(self, args);
  } else if (strcmp(method, "autostart") == 0) {
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL) set_autostart(fl_value_get_bool(args));
    result = fl_value_new_bool(has_autostart());
  } else if (strcmp(method, "notify") == 0) {
    if (!window_in_front(self)) {
      FlValue* actions = args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP
                             ? fl_value_lookup_string(args, "actions")
                             : nullptr;
      notify(self, string_arg(args, "title"), string_arg(args, "body"), string_arg(args, "key"),
             actions != nullptr && fl_value_get_type(actions) == FL_VALUE_TYPE_BOOL && fl_value_get_bool(actions));
    }
  } else if (strcmp(method, "unnotify") == 0) {
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
      g_application_withdraw_notification(G_APPLICATION(self), fl_value_get_string(args));
    }
  } else if (strcmp(method, "flash") == 0) {
    if (!window_in_front(self)) gtk_window_set_urgency_hint(self->window, TRUE);
  } else if (strcmp(method, "quit") == 0) {
    quit_app(self);
  } else {
    known = FALSE;
  }

  g_autoptr(FlMethodResponse) response = nullptr;
  if (known) {
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

static void gdk_events_cb(GdkEvent* event, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (event->type == GDK_BUTTON_PRESS && event->button.button == GDK_BUTTON_PRIMARY) {
    if (self->last_press != nullptr) gdk_event_free(reinterpret_cast<GdkEvent*>(self->last_press));
    self->last_press = reinterpret_cast<GdkEventButton*>(gdk_event_copy(event));
  }
  gtk_main_do_event(event);
}

static gboolean window_delete_cb(GtkWidget* widget, GdkEvent*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  remember_window(self);
  if (!self->keep_in_tray || self->quitting || self->indicator == nullptr) return FALSE;
  gtk_widget_hide(widget);
  g_autofree gchar* hint = config_file("tray-hint");
  if (!g_file_test(hint, G_FILE_TEST_EXISTS)) {
    g_autofree gchar* dir = g_path_get_dirname(hint);
    g_mkdir_with_parents(dir, 0700);
    g_file_set_contents(hint, "1", -1, nullptr);
    notify(self, label(self, "hintTitle", "Tiqotiqo is still in the tray"),
           label(self, "hintBody", "Reminders will keep coming. To quit, right-click the tray icon and choose Quit."));
  }
  return TRUE;
}

static gboolean window_key_press_cb(GtkWidget*, GdkEventKey* event, gpointer user_data) {
  const guint mods = event->state & gtk_accelerator_get_default_mod_mask();
  if (mods == GDK_CONTROL_MASK && (event->keyval == GDK_KEY_q || event->keyval == GDK_KEY_Q)) {
    quit_app(MY_APPLICATION(user_data));
    return TRUE;
  }
  return FALSE;
}

static void shape_corners(MyApplication* self, GdkWindowState state) {
  const int flush = GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN | GDK_WINDOW_STATE_TILED |
                    GDK_WINDOW_STATE_TOP_TILED | GDK_WINDOW_STATE_RIGHT_TILED | GDK_WINDOW_STATE_BOTTOM_TILED |
                    GDK_WINDOW_STATE_LEFT_TILED;
  const int corner = frame_round(GTK_WIDGET(self->window), GTK_WIDGET(self->view), (state & flush) == 0);
  if (corner == self->corner) return;
  self->corner = corner;
  if (self->splash != nullptr) splash_corner(self->splash, corner);
  if (self->window_channel == nullptr) return;
  g_autoptr(FlValue) value = fl_value_new_float(corner);
  fl_method_channel_invoke_method(self->window_channel, "corners", value, nullptr, nullptr, nullptr);
}

static gboolean window_state_cb(GtkWidget*, GdkEventWindowState* event, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->maximized = (event->new_window_state & GDK_WINDOW_STATE_MAXIMIZED) != 0;
  shape_corners(self, event->new_window_state);
  return FALSE;
}

static gboolean window_focus_in_cb(GtkWidget* widget, GdkEvent*, gpointer) {
  gtk_window_set_urgency_hint(GTK_WINDOW(widget), FALSE);
  return FALSE;
}

static void island_event(MyApplication* self, const char* event, FlValue* given) {
  g_autoptr(FlValue) value = given;
  if (self->island_channel == nullptr) return;
  fl_method_channel_invoke_method(self->island_channel, event, value, nullptr, nullptr, nullptr);
}

static std::vector<int32_t> int_list(FlValue* args) {
  std::vector<int32_t> out;
  if (args == nullptr) return out;
  switch (fl_value_get_type(args)) {
    case FL_VALUE_TYPE_INT32_LIST: {
      const int32_t* data = fl_value_get_int32_list(args);
      out.assign(data, data + fl_value_get_length(args));
      break;
    }
    case FL_VALUE_TYPE_INT64_LIST: {
      const int64_t* data = fl_value_get_int64_list(args);
      for (size_t i = 0; i < fl_value_get_length(args); i++) out.push_back(static_cast<int32_t>(data[i]));
      break;
    }
    case FL_VALUE_TYPE_LIST:
      for (size_t i = 0; i < fl_value_get_length(args); i++) {
        FlValue* v = fl_value_get_list_value(args, i);
        if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) out.push_back(static_cast<int32_t>(fl_value_get_int(v)));
      }
      break;
    default:
      break;
  }
  return out;
}

static void close_island(MyApplication* self) {
  delete self->island;
  self->island = nullptr;
}

static void island_method_cb(FlMethodChannel*, FlMethodCall* call, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  g_autoptr(FlValue) result = nullptr;

  if (strcmp(method, "open") == 0) {
    if (self->island == nullptr) {
      const char* why = IslandWindow::Unsupported();
      if (why != nullptr) {
        response = FL_METHOD_RESPONSE(fl_method_error_response_new("island", why, nullptr));
        fl_method_call_respond(call, response, nullptr);
        return;
      }
      self->island = new IslandWindow(fl_view_get_engine(self->view),
                                      [self](const char* event, FlValue* value) { island_event(self, event, value); });
      if (!self->island->Create()) {
        close_island(self);
        response = FL_METHOD_RESPONSE(
            fl_method_error_response_new("island", "Could not create the island window", nullptr));
        fl_method_call_respond(call, response, nullptr);
        return;
      }
    }
    result = fl_value_new_int(self->island->view_id());
  } else if (strcmp(method, "close") == 0) {
    close_island(self);
  } else if (strcmp(method, "app") == 0) {
    bring_to_front(self);
  } else if (self->island == nullptr) {
  } else if (strcmp(method, "shape") == 0) {
    self->island->SetShape(int_list(args));
  } else if (strcmp(method, "keyboard") == 0) {
    self->island->TakeKeyboard(args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL &&
                               fl_value_get_bool(args));
  } else if (strcmp(method, "size") == 0) {
    const std::vector<int32_t> size = int_list(args);
    if (size.size() == 2) self->island->SetSize(size[0], size[1]);
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  if (response == nullptr) response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  fl_method_call_respond(call, response, nullptr);
}

static void open_capture(MyApplication* self) {
  self->capture = FALSE;
  if (self->island != nullptr) {
    island_event(self, "capture", fl_value_new_null());
    return;
  }
  bring_to_front(self);
  if (self->window_channel != nullptr) {
    fl_method_channel_invoke_method(self->window_channel, "capture", nullptr, nullptr, nullptr, nullptr);
  }
}

static void capture_cb(GSimpleAction*, GVariant*, gpointer user_data) { open_capture(MY_APPLICATION(user_data)); }

static gboolean late_capture_cb(gpointer user_data) {
  open_capture(MY_APPLICATION(user_data));
  return G_SOURCE_REMOVE;
}

static gboolean show_if_lost_cb(gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (self->window != nullptr && self->indicator == nullptr) gtk_widget_show(GTK_WIDGET(self->window));
  return G_SOURCE_REMOVE;
}

static gboolean window_icon_cb(gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (self->window == nullptr) return G_SOURCE_REMOVE;
  GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(self->window));
  if (strcmp(G_OBJECT_TYPE_NAME(display), "GdkX11Display") != 0) return G_SOURCE_REMOVE;
  g_autofree gchar* icon = bundled_icon_path();
  if (icon != nullptr) gtk_window_set_icon_from_file(self->window, icon, nullptr);
  return G_SOURCE_REMOVE;
}

static void first_frame_cb(MyApplication* self, FlView* view) {
  g_timeout_add(400, window_icon_cb, self);
  if (self->capture) g_timeout_add(1500, late_capture_cb, self);
  if (self->start_hidden) {
    if (self->indicator == nullptr) g_timeout_add_seconds(15, show_if_lost_cb, self);
    return;
  }
  if (self->splash != nullptr) splash_leave(self->splash);
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

static void send_notify_click(MyApplication* self, GVariant* target, const gchar* action) {
  if (self->window_channel == nullptr) return;
  g_autoptr(FlValue) args = fl_value_new_map();
  if (target != nullptr && g_variant_is_of_type(target, G_VARIANT_TYPE_STRING)) {
    fl_value_set_string_take(args, "key", fl_value_new_string(g_variant_get_string(target, nullptr)));
  }
  fl_value_set_string_take(args, "action", fl_value_new_string(action));
  fl_method_channel_invoke_method(self->window_channel, "notifyClick", args, nullptr, nullptr, nullptr);
}

static void notify_click_cb(GSimpleAction*, GVariant* target, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  bring_to_front(self);
  send_notify_click(self, target, "open");
}

static void notify_done_cb(GSimpleAction*, GVariant* target, gpointer user_data) {
  send_notify_click(MY_APPLICATION(user_data), target, "done");
}

static void notify_snooze_cb(GSimpleAction*, GVariant* target, gpointer user_data) {
  send_notify_click(MY_APPLICATION(user_data), target, "snooze");
}

static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  if (self->window != nullptr) {
    bring_to_front(self);
    return;
  }

  GtkWindow* window = GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;
  g_autoptr(GKeyFile) keys = load_window_state();
  const int width = g_key_file_get_integer(keys, "window", "width", nullptr);
  const int height = g_key_file_get_integer(keys, "window", "height", nullptr);
  const bool sized = width >= 400 && height >= 480;
  gtk_window_set_default_size(window, sized ? width : 1360, sized ? height : 860);
  if (g_key_file_get_boolean(keys, "window", "maximized", nullptr) && g_getenv("TIQO_HIDDEN") == nullptr) {
    self->maximized = TRUE;
    gtk_window_maximize(window);
  }
  GdkGeometry least = {};
  least.min_width = 400;
  least.min_height = 480;
  gtk_window_set_geometry_hints(window, nullptr, &least, GDK_HINT_MIN_SIZE);
  if (g_getenv("TIQO_HIDDEN") != nullptr) gtk_window_set_default_size(window, 1500, 950);
  gtk_window_set_title(window, kTitle);

  GtkWidget* titlebar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
  gtk_widget_set_size_request(titlebar, -1, 0);
  gtk_window_set_titlebar(window, titlebar);
  GdkVisual* rgba_visual = gdk_screen_get_rgba_visual(gtk_window_get_screen(window));
  if (rgba_visual != nullptr) gtk_widget_set_visual(GTK_WIDGET(window), rgba_visual);

  g_signal_connect(window, "delete-event", G_CALLBACK(window_delete_cb), self);
  g_signal_connect(window, "key-press-event", G_CALLBACK(window_key_press_cb), self);
  g_signal_connect(window, "focus-in-event", G_CALLBACK(window_focus_in_cb), self);
  g_signal_connect(window, "window-state-event", G_CALLBACK(window_state_cb), self);
  gdk_event_handler_set(gdk_events_cb, self, nullptr);
  self->tray_watch = g_bus_watch_name(G_BUS_TYPE_SESSION, "org.kde.StatusNotifierWatcher", G_BUS_NAME_WATCHER_FLAGS_NONE,
                                      tray_host_cb, nullptr, self, nullptr);
  if (self->start_hidden) add_tray_icon(self);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  self->view = view;
  frame_init(GTK_WIDGET(window), GTK_WIDGET(view));
  g_autofree gchar* color = g_key_file_get_string(keys, "look", "color", nullptr);
  const gboolean light = g_key_file_get_boolean(keys, "look", "light", nullptr);
  apply_look(self, color != nullptr ? color : "#000000", light);
  gtk_widget_show(GTK_WIDGET(view));
  GtkWidget* stack = gtk_overlay_new();
  gtk_container_add(GTK_CONTAINER(stack), GTK_WIDGET(view));
  if (!self->start_hidden) {
    GdkRGBA background = {0, 0, 0, 1};
    if (color != nullptr) gdk_rgba_parse(&background, color);
    self->splash = splash_new(&background, light, g_key_file_get_boolean(keys, "look", "still", nullptr));
    gtk_overlay_add_overlay(GTK_OVERLAY(stack), self->splash);
    gtk_overlay_set_overlay_pass_through(GTK_OVERLAY(stack), self->splash, TRUE);
    g_object_add_weak_pointer(G_OBJECT(self->splash), reinterpret_cast<gpointer*>(&self->splash));
  }
  shape_corners(self, self->maximized ? GDK_WINDOW_STATE_MAXIMIZED : static_cast<GdkWindowState>(0));
  gtk_widget_show(stack);
  gtk_container_add(GTK_CONTAINER(window), stack);

  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb), self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlEngine* engine = fl_view_get_engine(view);
  self->window_channel = fl_method_channel_new(fl_engine_get_binary_messenger(engine), "tiqo/window",
                                               FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->window_channel, window_method_cb, self, nullptr);
  self->island_channel = fl_method_channel_new(fl_engine_get_binary_messenger(engine), "tiqo/island",
                                               FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->island_channel, island_method_cb, self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
  if (self->splash != nullptr) gtk_widget_show(GTK_WIDGET(window));
}

static gboolean my_application_local_command_line(GApplication* application, gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);
  gboolean capture = FALSE;
  for (gchar** a = self->dart_entrypoint_arguments; *a != nullptr; a++) {
    if (strcmp(*a, "--background") == 0) self->start_hidden = TRUE;
    if (strcmp(*a, "--capture") == 0) capture = TRUE;
    if (g_str_has_prefix(*a, "--data=")) {
      g_application_set_flags(application, G_APPLICATION_NON_UNIQUE);
    }
  }

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  if (capture && g_application_get_is_remote(application)) {
    g_action_group_activate_action(G_ACTION_GROUP(application), "capture", nullptr);
    *exit_status = 0;
    return TRUE;
  }
  self->capture = capture;
  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

static void time_zone_cb(GFileMonitor*, GFile*, GFile*, GFileMonitorEvent, gpointer) {
  static gboolean other = FALSE;
  other = !other;
  g_setenv("TZ", other ? ":/etc//localtime" : ":/etc/localtime", TRUE);
}

static void hold_time_zone(MyApplication* self) {
  const gchar* tz = g_getenv("TZ");
  if ((tz != nullptr && *tz) || !g_file_test("/etc/localtime", G_FILE_TEST_EXISTS)) return;
  g_autoptr(GFile) file = g_file_new_for_path("/etc/localtime");
  self->zone = g_file_monitor_file(file, G_FILE_MONITOR_WATCH_MOVES, nullptr, nullptr);
  if (self->zone == nullptr) return;
  g_setenv("TZ", ":/etc/localtime", TRUE);
  g_signal_connect(self->zone, "changed", G_CALLBACK(time_zone_cb), nullptr);
}

static void my_application_startup(GApplication* application) {
  hold_time_zone(MY_APPLICATION(application));
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);

  const struct {
    const gchar* name;
    GCallback cb;
  } actions[] = {
      {"notify-click", G_CALLBACK(notify_click_cb)},
      {"notify-done", G_CALLBACK(notify_done_cb)},
      {"notify-snooze", G_CALLBACK(notify_snooze_cb)},
  };
  for (const auto& a : actions) {
    g_autoptr(GSimpleAction) action = g_simple_action_new(a.name, G_VARIANT_TYPE_STRING);
    g_signal_connect(action, "activate", a.cb, application);
    g_action_map_add_action(G_ACTION_MAP(application), G_ACTION(action));
  }
  g_autoptr(GSimpleAction) capture = g_simple_action_new("capture", nullptr);
  g_signal_connect(capture, "activate", G_CALLBACK(capture_cb), application);
  g_action_map_add_action(G_ACTION_MAP(application), G_ACTION(capture));
}

static void my_application_shutdown(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  close_island(self);
  if (self->tray_watch != 0) g_bus_unwatch_name(self->tray_watch);
  self->tray_watch = 0;
  g_clear_object(&self->window_channel);
  g_clear_object(&self->island_channel);
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_pointer(&self->labels, g_hash_table_unref);
  g_clear_pointer(&self->color, g_free);
  g_clear_object(&self->zone);
  if (self->last_press != nullptr) {
    gdk_event_free(reinterpret_cast<GdkEvent*>(self->last_press));
    self->last_press = nullptr;
  }
  g_clear_object(&self->window_channel);
  g_clear_object(&self->island_channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line = my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  g_set_prgname(APPLICATION_ID);

#if GLIB_CHECK_VERSION(2, 74, 0)
  const GApplicationFlags flags = G_APPLICATION_DEFAULT_FLAGS;
#else
  const GApplicationFlags flags = G_APPLICATION_FLAGS_NONE;
#endif
  return MY_APPLICATION(g_object_new(my_application_get_type(), "application-id", APPLICATION_ID, "flags",
                                     flags, nullptr));
}
