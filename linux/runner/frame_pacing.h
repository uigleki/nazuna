#ifndef RUNNER_FRAME_PACING_H_
#define RUNNER_FRAME_PACING_H_

#include <gtk/gtk.h>

// Lets Dart ask for frames in step with the display |window| is on.
void frame_pacing_init(GtkWidget* window);

#endif  // RUNNER_FRAME_PACING_H_
