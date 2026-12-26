#include "glass.h"

#include <cmath>

#if defined(GDK_WINDOWING_WAYLAND) && defined(HAVE_WAYLAND_CLIENT)
#include <gdk/gdkwayland.h>
#include <wayland-client.h>

#include <cstring>
#define TIQO_BLUR 1
#endif

namespace {

gboolean glassy = FALSE;
gboolean rounded = FALSE;
GtkCssProvider* sheet = nullptr;

#ifdef TIQO_BLUR

extern const wl_interface kBlur;
const wl_interface* kCreateTypes[] = {&kBlur, &wl_surface_interface};
const wl_interface* kUnsetTypes[] = {&wl_surface_interface};
const wl_interface* kRegionTypes[] = {&wl_region_interface};
const wl_message kManagerRequests[] = {{"create", "no", kCreateTypes}, {"unset", "o", kUnsetTypes}};
const wl_message kBlurRequests[] = {{"commit", "", nullptr}, {"set_region", "?o", kRegionTypes}, {"release", "", nullptr}};
const wl_interface kManager = {"org_kde_kwin_blur_manager", 1, 2, kManagerRequests, 0, nullptr};
const wl_interface kBlur = {"org_kde_kwin_blur", 1, 3, kBlurRequests, 0, nullptr};

wl_proxy* manager = nullptr;
bool searched = false;
wl_proxy* current = nullptr;  // Vivo mientras dure: al soltarlo, KWin deja de difuminar.

void found(void*, wl_registry* registry, uint32_t name, const char* interface, uint32_t) {
  if (strcmp(interface, kManager.name) == 0) {
    manager = static_cast<wl_proxy*>(wl_registry_bind(registry, name, &kManager, 1));
  }
}

void lost(void*, wl_registry*, uint32_t) {}

const wl_registry_listener kListener = {found, lost};

wl_proxy* blur_manager(wl_display* display) {
  if (searched) return manager;
  searched = true;
  wl_event_queue* queue = wl_display_create_queue(display);
  auto* wrapped = static_cast<wl_display*>(wl_proxy_create_wrapper(display));
  wl_proxy_set_queue(reinterpret_cast<wl_proxy*>(wrapped), queue);
  wl_registry* registry = wl_display_get_registry(wrapped);
  wl_proxy_wrapper_destroy(wrapped);
  wl_registry_add_listener(registry, &kListener, nullptr);
  wl_display_roundtrip_queue(display, queue);
  wl_registry_destroy(registry);
  if (manager != nullptr) wl_proxy_set_queue(manager, nullptr);
  wl_event_queue_destroy(queue);
  return manager;
}

void drop() {
  if (current == nullptr) return;
  wl_proxy_marshal(current, 2);
  wl_proxy_destroy(current);
  current = nullptr;
}

void blur(GtkWidget* window, GtkWidget* content, gboolean on) {
  GdkWindow* gdk = gtk_widget_get_window(window);
  GdkDisplay* display = gtk_widget_get_display(window);
  if (gdk == nullptr || !GDK_IS_WAYLAND_DISPLAY(display) || !gtk_widget_get_mapped(window)) return;
  wl_surface* surface = gdk_wayland_window_get_wl_surface(gdk);
  wl_proxy* m = surface != nullptr ? blur_manager(gdk_wayland_display_get_wl_display(display)) : nullptr;
  if (m == nullptr) return;
  if (!on) {
    wl_proxy_marshal(m, 1, surface);
    drop();
  } else {
    int x = 0, y = 0;
    gtk_widget_translate_coordinates(content, window, 0, 0, &x, &y);
    GtkAllocation outer;
    gtk_widget_get_allocation(window, &outer);
    wl_region* region = wl_compositor_create_region(gdk_wayland_display_get_wl_compositor(display));
    const int w = gtk_widget_get_allocated_width(content), h = gtk_widget_get_allocated_height(content);
    const int r = rounded ? kCorner : 0;
    if (r == 0) {
      wl_region_add(region, 0, 0, x + outer.x + w, y + outer.y + h);
    } else {
      wl_region_add(region, 0, r, w, h - 2 * r);
      for (int i = 0; i < r; i++) {
        const int in = static_cast<int>(std::ceil(r - std::sqrt(r * r - (r - i - .5) * (r - i - .5))));
        wl_region_add(region, in, i, w - 2 * in, 1);
        wl_region_add(region, in, h - 1 - i, w - 2 * in, 1);
      }
    }
    wl_proxy* b = wl_proxy_marshal_constructor(m, 0, &kBlur, nullptr, surface);
    wl_proxy_marshal(b, 1, region);
    wl_proxy_marshal(b, 0);
    wl_region_destroy(region);
    drop();
    current = b;
  }
  gtk_widget_queue_draw(window);
}

#else

void blur(GtkWidget*, GtkWidget*, gboolean) {}

#endif

void resized(GtkWidget* content, GdkRectangle*, gpointer window) {
  if (glassy) blur(GTK_WIDGET(window), content, TRUE);
}

gboolean mapped(GtkWidget* window, GdkEvent*, gpointer content) {
  if (glassy) blur(window, GTK_WIDGET(content), TRUE);
  return FALSE;
}

}  // namespace

gboolean glass_supported(GtkWidget* window) {
  GdkScreen* screen = gtk_widget_get_screen(window);
  return gdk_screen_is_composited(screen) && gdk_screen_get_rgba_visual(screen) != nullptr;
}

void frame_init(GtkWidget* window, GtkWidget* content) {
  sheet = gtk_css_provider_new();
  gtk_style_context_add_provider_for_screen(gtk_widget_get_screen(window), GTK_STYLE_PROVIDER(sheet),
                                            GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
  gtk_style_context_add_class(gtk_widget_get_style_context(window), "tiqo");
  g_signal_connect(content, "size-allocate", G_CALLBACK(resized), window);
  g_signal_connect_after(window, "map-event", G_CALLBACK(mapped), content);
}

void frame_color(const gchar* color) {
  g_autofree gchar* css = g_strdup_printf(
      "window.tiqo, window.tiqo.background { background: %s; }"
      "window.tiqo.tiqo-glass, window.tiqo.tiqo-glass.background { background: transparent; }"
      "window.tiqo.tiqo-round, window.tiqo.tiqo-round decoration { border-radius: %dpx; }"
      "window.tiqo.tiqo-round decoration { border: none; margin: 10px;"
      " box-shadow: 0 10px 28px rgba(0, 0, 0, .26), 0 2px 8px rgba(0, 0, 0, .18); }"
      "window.tiqo.tiqo-round:backdrop decoration {"
      " box-shadow: 0 6px 20px rgba(0, 0, 0, .18), 0 2px 6px rgba(0, 0, 0, .12); }",
      color, kCorner);
  gtk_css_provider_load_from_data(sheet, css, -1, nullptr);
}

int frame_round(GtkWidget* window, GtkWidget* content, gboolean on) {
  on = on && glass_supported(window);
  if (rounded != on) {
    rounded = on;
    GtkStyleContext* style = gtk_widget_get_style_context(window);
    on ? gtk_style_context_add_class(style, "tiqo-round") : gtk_style_context_remove_class(style, "tiqo-round");
    if (glassy) blur(window, content, TRUE);
  }
  return rounded ? kCorner : 0;
}

void glass_set(GtkWidget* window, GtkWidget* content, gboolean on) {
  if (glassy == on) return;
  glassy = on;
  GtkStyleContext* style = gtk_widget_get_style_context(window);
  on ? gtk_style_context_add_class(style, "tiqo-glass") : gtk_style_context_remove_class(style, "tiqo-glass");
  blur(window, content, on);
}
