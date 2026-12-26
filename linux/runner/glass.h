#ifndef RUNNER_GLASS_H_
#define RUNNER_GLASS_H_

#include <gtk/gtk.h>

constexpr int kCorner = 14;

void frame_init(GtkWidget* window, GtkWidget* content);
void frame_color(const gchar* color);

int frame_round(GtkWidget* window, GtkWidget* content, gboolean on);

gboolean glass_supported(GtkWidget* window);

void glass_set(GtkWidget* window, GtkWidget* content, gboolean on);

#endif  // RUNNER_GLASS_H_
