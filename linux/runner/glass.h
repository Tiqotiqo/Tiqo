#ifndef RUNNER_GLASS_H_
#define RUNNER_GLASS_H_

#include <gtk/gtk.h>

gboolean glass_supported(GtkWidget* window);

void glass_set(GtkWidget* window, GtkWidget* content, gboolean on);

#endif  // RUNNER_GLASS_H_
