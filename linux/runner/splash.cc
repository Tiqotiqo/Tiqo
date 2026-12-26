#include "splash.h"

#include <algorithm>
#include <cmath>

namespace {

constexpr double kEnter = 240;  // ms
constexpr double kFade = 170;
constexpr double kLeave = 280;
constexpr double kSize = 112;

struct Splash {
  GdkRGBA background;
  gboolean light;
  gboolean still;
  gint64 born;
  gint64 left;
  int corner;
};

double since(gint64 from, GtkWidget* widget) {
  GdkFrameClock* clock = gtk_widget_get_frame_clock(widget);
  const gint64 now = clock != nullptr ? gdk_frame_clock_get_frame_time(clock) : g_get_monotonic_time();
  return std::max<double>(0, (now - from) / 1000.0);
}

double unit(double v) { return std::clamp(v, 0.0, 1.0); }

void eye(cairo_t* cr, double x, double y) {
  cairo_new_sub_path(cr);
  cairo_save(cr);
  cairo_translate(cr, x, y);
  cairo_rotate(cr, 10 * G_PI / 180);
  cairo_scale(cr, 44, 80);
  cairo_arc(cr, 0, 0, 1, 0, 2 * G_PI);
  cairo_restore(cr);
}

void tiqo(cairo_t* cr) {
  cairo_move_to(cr, 136, 512);
  cairo_curve_to(cr, 122, 420, 214, 352, 294, 392);
  cairo_curve_to(cr, 336, 413, 372, 446, 396, 462);
  cairo_curve_to(cr, 410, 471, 424, 470, 436, 458);
  cairo_curve_to(cr, 530, 368, 642, 252, 718, 178);
  cairo_curve_to(cr, 786, 112, 924, 150, 906, 258);
  cairo_curve_to(cr, 898, 312, 756, 556, 636, 724);
  cairo_curve_to(cr, 566, 822, 470, 890, 370, 874);
  cairo_curve_to(cr, 270, 858, 206, 790, 178, 702);
  cairo_curve_to(cr, 156, 632, 140, 576, 136, 512);
  cairo_close_path(cr);
  eye(cr, 349.5, 663.5);
  eye(cr, 494.5, 670.5);
  cairo_set_fill_rule(cr, CAIRO_FILL_RULE_EVEN_ODD);
}

gboolean draw(GtkWidget* widget, cairo_t* cr, gpointer data) {
  auto* s = static_cast<Splash*>(data);
  double scale = 1, ink = 1, cover = 1;
  if (!s->still) {
    const double in = 1 - std::pow(1 - unit(since(s->born, widget) / kEnter), 3);
    scale = .8 + .2 * in;
    ink = in;
    if (s->left != 0) {
      const double t = since(s->left, widget);
      const double out = unit(t / kLeave);
      cover = 1 - unit(t / kFade);
      scale *= 1 + 2.2 * out * out;
      ink *= 1 - out;
    }
  }
  const GdkRGBA& b = s->background;
  cairo_set_source_rgba(cr, b.red, b.green, b.blue, cover);
  const double w = gtk_widget_get_allocated_width(widget), h = gtk_widget_get_allocated_height(widget), r = s->corner;
  cairo_new_sub_path(cr);
  cairo_arc(cr, w - r, r, r, -G_PI / 2, 0);
  cairo_arc(cr, w - r, h - r, r, 0, G_PI / 2);
  cairo_arc(cr, r, h - r, r, G_PI / 2, G_PI);
  cairo_arc(cr, r, r, r, G_PI, 1.5 * G_PI);
  cairo_close_path(cr);
  cairo_fill(cr);
  if (ink <= 0) return FALSE;
  cairo_translate(cr, w / 2, h / 2);
  cairo_scale(cr, scale * kSize / 780, scale * kSize / 780);
  cairo_translate(cr, -521, -500);
  tiqo(cr);
  const double tone = s->light ? .07 : .96;
  cairo_set_source_rgba(cr, tone, tone, tone, ink);
  cairo_fill(cr);
  return FALSE;
}

gboolean tick(GtkWidget* widget, GdkFrameClock*, gpointer data) {
  auto* s = static_cast<Splash*>(data);
  if (s->left != 0 && since(s->left, widget) >= kLeave) {
    gtk_widget_destroy(widget);
    return G_SOURCE_REMOVE;
  }
  if (s->left == 0 && since(s->born, widget) > kEnter + 50) return G_SOURCE_CONTINUE;
  gtk_widget_queue_draw(widget);
  return G_SOURCE_CONTINUE;
}

void release(gpointer data, GClosure*) { delete static_cast<Splash*>(data); }

}  // namespace

GtkWidget* splash_new(const GdkRGBA* background, gboolean light, gboolean still) {
  gboolean moves = TRUE;
  g_object_get(gtk_settings_get_default(), "gtk-enable-animations", &moves, nullptr);
  auto* s = new Splash{*background, light, still || !moves, g_get_monotonic_time(), 0, 0};
  GtkWidget* area = gtk_drawing_area_new();
  g_object_set_data(G_OBJECT(area), "splash", s);
  g_signal_connect_data(area, "draw", G_CALLBACK(draw), s, release, static_cast<GConnectFlags>(0));
  if (!s->still) gtk_widget_add_tick_callback(area, tick, s, nullptr);
  gtk_widget_show(area);
  return area;
}

void splash_corner(GtkWidget* splash, int radius) {
  auto* s = static_cast<Splash*>(g_object_get_data(G_OBJECT(splash), "splash"));
  if (s == nullptr || s->corner == radius) return;
  s->corner = radius;
  gtk_widget_queue_draw(splash);
}

void splash_leave(GtkWidget* splash) {
  auto* s = static_cast<Splash*>(g_object_get_data(G_OBJECT(splash), "splash"));
  if (s == nullptr || s->left != 0) return;
  if (s->still) {
    gtk_widget_destroy(splash);
    return;
  }
  s->left = g_get_monotonic_time();
  gtk_widget_queue_draw(splash);
}
