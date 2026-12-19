#include "my_application.h"

#include <dlfcn.h>
#include <flutter_linux/flutter_linux.h>
#include <gdk/gdkkeysyms.h>
#include <glib/gstdio.h>

#include <cstring>
#include <memory>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "island_window.h"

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
  FlMethodChannel* window_channel;
  FlMethodChannel* island_channel;
  IslandWindow* island;
  GdkEventButton* last_press;  // Último clic en la ventana: lo necesita el arrastre de ventana.
  gboolean start_hidden;       // --background: arranque con la sesión, sin ventana.
  gboolean keep_in_tray;
  gboolean quitting;
  void* indicator;
  GtkWidget* tray_open;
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

static gchar* autostart_file() {
  g_autofree gchar* name = g_strconcat(APPLICATION_ID, ".desktop", nullptr);
  return g_build_filename(g_get_user_config_dir(), "autostart", name, nullptr);
}

static gboolean has_autostart() {
  g_autofree gchar* path = autostart_file();
  return g_file_test(path, G_FILE_TEST_EXISTS);
}

static void set_autostart(gboolean on) {
  g_autofree gchar* path = autostart_file();
  if (!on) {
    g_remove(path);
    return;
  }
  g_autofree gchar* exe = exe_path();
  if (exe == nullptr) return;
  g_autofree gchar* dir = g_path_get_dirname(path);
  g_mkdir_with_parents(dir, 0700);
  g_autofree gchar* icon = bundled_icon_path();
  g_autofree gchar* quoted = g_shell_quote(exe);
  g_autofree gchar* text = g_strdup_printf(
      "[Desktop Entry]\n"
      "Type=Application\n"
      "Name=%s\n"
      "Comment=Tasks, calendar, habits and Focus\n"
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
  GtkWidget* quit = gtk_menu_item_new_with_label(label(self, "quit", "Quit"));
  self->tray_open = open;
  self->tray_quit = quit;
  g_signal_connect(open, "activate", G_CALLBACK(tray_open_cb), self);
  g_signal_connect(quit, "activate", G_CALLBACK(tray_quit_cb), self);
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), open);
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

static const gchar* string_arg(FlValue* args, const gchar* key) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) return "";
  FlValue* v = fl_value_lookup_string(args, key);
  return v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_STRING ? fl_value_get_string(v) : "";
}

static void set_labels(MyApplication* self, FlValue* args) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) return;
  if (self->labels == nullptr) self->labels = g_hash_table_new_full(g_str_hash, g_str_equal, g_free, g_free);
  for (const gchar* key : {"open", "quit", "done", "snooze", "hintTitle", "hintBody"}) {
    const gchar* text = string_arg(args, key);
    if (*text) g_hash_table_insert(self->labels, g_strdup(key), g_strdup(text));
  }
  if (self->tray_open != nullptr)
    gtk_menu_item_set_label(GTK_MENU_ITEM(self->tray_open), label(self, "open", "Open Tiqotiqo"));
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

static gboolean window_focus_in_cb(GtkWidget* widget, GdkEvent*, gpointer) {
  gtk_window_set_urgency_hint(GTK_WINDOW(widget), FALSE);
  return FALSE;
}

static void island_event(MyApplication* self, const char* event, bool on) {
  if (self->island_channel == nullptr) return;
  g_autoptr(FlValue) value = fl_value_new_bool(on);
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
                                      [self](const char* event, bool on) { island_event(self, event, on); });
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

static void first_frame_cb(MyApplication* self, FlView* view) {
  if (self->start_hidden && self->indicator != nullptr) return;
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
  gtk_window_set_default_size(window, 1360, 860);
  if (g_getenv("TIQO_HIDDEN") != nullptr) gtk_window_set_default_size(window, 1500, 950);
  gtk_window_set_title(window, kTitle);
  g_autofree gchar* icon = bundled_icon_path();
  if (icon != nullptr) gtk_window_set_icon_from_file(window, icon, nullptr);

  GtkWidget* titlebar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
  gtk_widget_set_size_request(titlebar, -1, 0);
  gtk_window_set_titlebar(window, titlebar);

  g_signal_connect(window, "delete-event", G_CALLBACK(window_delete_cb), self);
  g_signal_connect(window, "key-press-event", G_CALLBACK(window_key_press_cb), self);
  g_signal_connect(window, "focus-in-event", G_CALLBACK(window_focus_in_cb), self);
  gdk_event_handler_set(gdk_events_cb, self, nullptr);
  if (self->start_hidden) add_tray_icon(self);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  self->view = view;
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#171717");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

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
}

static gboolean my_application_local_command_line(GApplication* application, gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);
  for (gchar** a = self->dart_entrypoint_arguments; *a != nullptr; a++) {
    if (strcmp(*a, "--background") == 0) self->start_hidden = TRUE;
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

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

static void my_application_startup(GApplication* application) {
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
}

static void my_application_shutdown(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  close_island(self);
  g_clear_object(&self->window_channel);
  g_clear_object(&self->island_channel);
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_pointer(&self->labels, g_hash_table_unref);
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
