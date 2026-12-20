#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"
#include "frame_pacing.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* window;
  FlMethodChannel* channel;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

static void lay_out_again(GtkWidget* widget, gpointer) {
  gtk_widget_queue_resize(widget);
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_forall(GTK_CONTAINER(widget), lay_out_again, nullptr);
  }
}

static void present(MyApplication* self) {
  gtk_window_present(self->window);
  // Flutter looks for the new surface of a window that was hidden when it is mapped, which is too early, and when it is laid out.
  lay_out_again(gtk_bin_get_child(GTK_BIN(self->window)), nullptr);
  fl_method_channel_invoke_method(self->channel, "shown", nullptr, nullptr,
                                  nullptr, nullptr);
}

// Dart decides whether closing hides the window or quits
static gboolean delete_event_cb(MyApplication* self) {
  fl_method_channel_invoke_method(self->channel, "closing", nullptr, nullptr,
                                  nullptr, nullptr);
  return TRUE;
}

static void path_chosen_cb(GtkNativeDialog* dialog, int response,
                             gpointer user_data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(user_data);
  g_autofree gchar* path =
      response == GTK_RESPONSE_ACCEPT
          ? gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dialog))
          : nullptr;
  g_autoptr(FlValue) result =
      path == nullptr ? fl_value_new_null() : fl_value_new_string(path);
  fl_method_call_respond_success(call, result, nullptr);
  g_object_unref(dialog);
}

// The title Dart gives a file dialog, in the app's language.
static const gchar* title_of(FlMethodCall* call) {
  return fl_value_get_string(
      fl_value_lookup_string(fl_method_call_get_args(call), "title"));
}

static void method_call_cb(FlMethodChannel* channel, FlMethodCall* call,
                           gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(call);
  if (strcmp(method, "pickFolder") == 0) {
    GtkFileChooserNative* dialog = gtk_file_chooser_native_new(
        title_of(call), self->window,
        GTK_FILE_CHOOSER_ACTION_SELECT_FOLDER, nullptr, nullptr);
    g_signal_connect(dialog, "response", G_CALLBACK(path_chosen_cb),
                     g_object_ref(call));
    gtk_native_dialog_show(GTK_NATIVE_DIALOG(dialog));
    return;
  }
  if (strcmp(method, "openPlaylist") == 0 ||
      strcmp(method, "savePlaylist") == 0) {
    const gboolean save = strcmp(method, "savePlaylist") == 0;
    GtkFileChooserNative* dialog = gtk_file_chooser_native_new(
        title_of(call), self->window,
        save ? GTK_FILE_CHOOSER_ACTION_SAVE : GTK_FILE_CHOOSER_ACTION_OPEN,
        nullptr, nullptr);
    GtkFileFilter* filter = gtk_file_filter_new();
    gtk_file_filter_set_name(filter, "M3U");
    gtk_file_filter_add_pattern(filter, "*.m3u");
    gtk_file_filter_add_pattern(filter, "*.m3u8");
    gtk_file_filter_add_pattern(filter, "*.M3U");
    gtk_file_filter_add_pattern(filter, "*.M3U8");
    gtk_file_chooser_add_filter(GTK_FILE_CHOOSER(dialog), filter);
    if (save) {
      FlValue* args = fl_method_call_get_args(call);
      FlValue* name = fl_value_lookup_string(args, "name");
      gtk_file_chooser_set_do_overwrite_confirmation(GTK_FILE_CHOOSER(dialog),
                                                     TRUE);
      gtk_file_chooser_set_current_name(GTK_FILE_CHOOSER(dialog),
                                        fl_value_get_string(name));
    }
    g_signal_connect(dialog, "response", G_CALLBACK(path_chosen_cb),
                     g_object_ref(call));
    gtk_native_dialog_show(GTK_NATIVE_DIALOG(dialog));
    return;
  }
  if (strcmp(method, "raise") == 0) {
    FlValue* args = fl_method_call_get_args(call);
    if (fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      gtk_window_set_startup_id(
          self->window, fl_value_get_string(fl_value_lookup_string(
                            args, "activationToken")));
    }
    present(self);
  } else if (strcmp(method, "hide") == 0) {
    gtk_widget_hide(GTK_WIDGET(self->window));
  } else if (strcmp(method, "quit") == 0) {
    g_application_quit(G_APPLICATION(self));
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, nullptr, nullptr);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  // A second launch activates the instance that is already running
  if (self->window != nullptr) {
    present(self);
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1180, 760);

  gtk_window_set_title(window, "Nazuna");
  self->window = window;
  g_signal_connect_swapped(window, "delete-event", G_CALLBACK(delete_event_cb),
                           self);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#141316");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));
  frame_pacing_init(GTK_WIDGET(window));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "nazuna/platform", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, method_call_cb, self,
                                            nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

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

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_DEFAULT_FLAGS, nullptr));
}
