// On Linux, Flutter starts frames from a fixed 60 Hz timer that knows nothing of the display, and offers no way to replace it.
// The timer is a task in the engine's GLib task runner.
// These definitions of g_timeout_add() and g_get_monotonic_time(), which take precedence over the ones in GLib, let that task run early, whenever the display is ready for a frame.
//
// Without a visible window there are no display ticks, and the engine's own timer goes on as before.
// The same goes for X11.
//
// Written against Flutter 3.50.3, and it fails silently: once the engine stops setting its timer this way, the app is back at 60 Hz.
// Measure with tool/frame_probe.dart after every Flutter upgrade.
// The task runner is already different in https://github.com/flutter/flutter/pull/194525.
//
// Delete this file and DisplayBinding once Flutter follows the display itself: https://github.com/flutter/flutter/issues/191245

#include "frame_pacing.h"

#include <dlfcn.h>
#include <wayland-client.h>
#include <wayland-egl-core.h>

#include <atomic>
#include <cmath>
#include <cstring>

namespace {

// The engine's timer is never further away than one 60 Hz frame.
constexpr gint64 kEngineFrame = 17000;

struct Wakeup {
  GSourceFunc function;
  gpointer data;
  guint64 number;
};

GMutex mutex;
Wakeup latest = {};
guint64 count = 0;

// What the next reading of the clock on this thread is ahead by.
thread_local gint64 ahead = 0;

GtkWidget* window = nullptr;

// Guards what Flutter presents to and its ticks: Flutter replaces them on its raster thread, while the ticks arrive on the GTK thread.
GMutex surface_mutex;
// What Flutter presents its frames to
struct wl_egl_window* egl_window = nullptr;
struct wl_surface* surface = nullptr;
// Fire when the compositor wants the frame after the one they were asked with.
// With two of them, a frame can be drawn while the one before it still is, which a slow GPU needs to keep up with the display.
struct wl_callback* ticks[2] = {};

bool wanted = false;
// Runs the next frame when its time has come
GSource* timer = nullptr;
// When the display refreshed, as far as the ticks tell
double refresh = 0;
// When the frame being run is for, or zero while none is.
gint64 frame_time = 0;
gint64 last_run = 0;
gint64 last_time = 0;

gint64 now() {
  static auto real = reinterpret_cast<gint64 (*)()>(
      dlsym(RTLD_NEXT, "g_get_monotonic_time"));
  return real();
}

bool is_engine_function(GSourceFunc function) {
  static std::atomic<GSourceFunc> known{nullptr};
  if (function == known) {
    return true;
  }
  Dl_info info;
  if (dladdr(reinterpret_cast<void*>(function), &info) == 0 ||
      info.dli_fname == nullptr ||
      strstr(info.dli_fname, "libflutter_linux_gtk") == nullptr) {
    return false;
  }
  known = function;
  return true;
}

// Running tasks early leaves the source that was to run them behind.
// The task runner plans its next wakeup whenever it runs, so only the latest counts.
gboolean wake_up(gpointer data) {
  auto* wakeup = static_cast<Wakeup*>(data);
  g_mutex_lock(&mutex);
  bool current = wakeup->number == latest.number;
  g_mutex_unlock(&mutex);
  return current ? wakeup->function(wakeup->data) : G_SOURCE_REMOVE;
}

// Runs the engine's tasks that are due within |margin| microseconds
void run_tasks(gint64 margin) {
  g_mutex_lock(&mutex);
  Wakeup wakeup = latest;
  latest.number = ++count;
  g_mutex_unlock(&mutex);
  if (wakeup.function == nullptr) {
    return;
  }
  ahead = margin;
  wakeup.function(wakeup.data);
  ahead = 0;
}

// The time between two frames of the display, in microseconds
double refresh_interval() {
  GdkMonitor* monitor =
      window == nullptr || gtk_widget_get_window(window) == nullptr
          ? nullptr
          : gdk_display_get_monitor_at_window(gtk_widget_get_display(window),
                                              gtk_widget_get_window(window));
  int rate = monitor == nullptr ? 0 : gdk_monitor_get_refresh_rate(monitor);
  return 1e9 / (rate > 0 ? rate : 60000);
}

double closest_refresh(gint64 time) {
  double interval = refresh_interval();
  return refresh + round((time - refresh) / interval) * interval;
}

void plan_frame();

void on_tick(void*, struct wl_callback* callback, uint32_t) {
  bool current = false;
  g_mutex_lock(&surface_mutex);
  for (auto& tick : ticks) {
    if (tick == callback) {
      g_clear_pointer(&tick, wl_callback_destroy);
      current = true;
    }
  }
  g_mutex_unlock(&surface_mutex);
  // The raster thread can destroy a tick that is already being delivered
  if (!current) {
    return;
  }
  // Ticks arrive with some delay that varies.
  // Motion looks even only when it is drawn for evenly spaced times.
  gint64 arrived = now();
  double expected = closest_refresh(arrived);
  refresh = arrived - refresh > G_USEC_PER_SEC
                ? arrived
                : expected + (arrived - expected) * 0.1;
  plan_frame();
}

// Returns whether there was a surface to ask, with a tick to spare
bool ask_for_tick() {
  static const struct wl_callback_listener listener = {on_tick};
  g_mutex_lock(&surface_mutex);
  struct wl_callback** tick = ticks[0] == nullptr ? &ticks[0] : &ticks[1];
  bool asked = surface != nullptr && *tick == nullptr;
  if (asked) {
    // Takes effect with the next frame Flutter presents.
    // Committing here would get in the way of the raster thread, which does that.
    *tick = wl_surface_frame(surface);
    wl_callback_add_listener(*tick, &listener, nullptr);
  }
  g_mutex_unlock(&surface_mutex);
  return asked;
}

void run_frame() {
  wanted = false;
  last_run = now();
  frame_time = last_time =
      MAX(closest_refresh(last_run), last_time + refresh_interval() / 2);
  // The timer task posts the one that runs the frame
  run_tasks(kEngineFrame);
  run_tasks(0);
  frame_time = 0;
}

void plan_frame() {
  g_mutex_lock(&surface_mutex);
  bool possible = surface != nullptr && !(ticks[0] && ticks[1]);
  g_mutex_unlock(&surface_mutex);
  if (!wanted || !possible) {
    return;
  }
  // A frame that follows another leaves the tick some time to arrive first.
  double next = closest_refresh(last_run) + refresh_interval() + 500;
  g_source_set_ready_time(timer, MAX(next, 0));
}

gboolean on_timer(gpointer) {
  g_source_set_ready_time(timer, -1);
  if (wanted && ask_for_tick()) {
    run_frame();
  }
  return G_SOURCE_CONTINUE;
}

gboolean dispatch(GSource*, GSourceFunc function, gpointer data) {
  return function(data);
}

void on_destroy() { window = nullptr; }

}  // namespace

void frame_pacing_init(GtkWidget* widget) {
  static GSourceFuncs functions = {nullptr, nullptr, dispatch, nullptr};
  timer = g_source_new(&functions, sizeof(GSource));
  g_source_set_callback(timer, on_timer, nullptr, nullptr);
  g_source_attach(timer, nullptr);
  window = widget;
  g_signal_connect(widget, "destroy", G_CALLBACK(on_destroy), nullptr);
}

extern "C" {

__attribute__((visibility("default"))) gint64 g_get_monotonic_time() {
  gint64 time = now() + ahead;
  ahead = 0;
  return time;
}

__attribute__((visibility("default"))) guint g_timeout_add(
    guint interval, GSourceFunc function, gpointer data) {
  if (!is_engine_function(function)) {
    return g_timeout_add_full(G_PRIORITY_DEFAULT, interval, function, data,
                              nullptr);
  }
  auto* wakeup = g_new(Wakeup, 1);
  g_mutex_lock(&mutex);
  *wakeup = latest = {function, data, ++count};
  g_mutex_unlock(&mutex);
  return g_timeout_add_full(G_PRIORITY_DEFAULT, interval, wake_up, wakeup,
                            g_free);
}

__attribute__((visibility("default"))) struct wl_egl_window*
wl_egl_window_create(struct wl_surface* target, int width, int height) {
  static auto real =
      reinterpret_cast<struct wl_egl_window* (*)(struct wl_surface*, int, int)>(
          dlsym(RTLD_NEXT, "wl_egl_window_create"));
  // No opaque region: a compositor stops sending frame callbacks to the GTK window it would hide, and GTK holds pointer motion until the next one.
  struct wl_egl_window* created = real(target, width, height);
  g_mutex_lock(&surface_mutex);
  surface = target;
  egl_window = created;
  g_mutex_unlock(&surface_mutex);
  return created;
}

// GTK replaces the surface of a window that was hidden
__attribute__((visibility("default"))) void wl_egl_window_destroy(
    struct wl_egl_window* target) {
  static auto real = reinterpret_cast<void (*)(struct wl_egl_window*)>(
      dlsym(RTLD_NEXT, "wl_egl_window_destroy"));
  g_mutex_lock(&surface_mutex);
  if (target == egl_window) {
    g_clear_pointer(&ticks[0], wl_callback_destroy);
    g_clear_pointer(&ticks[1], wl_callback_destroy);
    surface = nullptr;
    egl_window = nullptr;
  }
  g_mutex_unlock(&surface_mutex);
  real(target);
}

// Called from Dart, on the same thread as GTK

__attribute__((visibility("default"))) void nazuna_request_tick() {
  wanted = true;
  plan_frame();
}

// The time the frame being run is for, in microseconds.
// Zero when the display isn't ticking, and -1 when the frame should wait for its turn.
__attribute__((visibility("default"))) gint64 nazuna_frame_time() {
  if (frame_time != 0) {
    return frame_time;
  }
  g_mutex_lock(&surface_mutex);
  bool presenting = surface != nullptr;
  g_mutex_unlock(&surface_mutex);
  bool ticking = presenting && now() - last_run < kEngineFrame;
  return ticking ? -1 : 0;
}

}
