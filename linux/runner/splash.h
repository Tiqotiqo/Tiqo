#ifndef RUNNER_SPLASH_H_
#define RUNNER_SPLASH_H_

#include <gtk/gtk.h>

GtkWidget* splash_new(const GdkRGBA* background, gboolean light, gboolean still);

void splash_corner(GtkWidget* splash, int radius);

void splash_leave(GtkWidget* splash);

#endif  // RUNNER_SPLASH_H_
