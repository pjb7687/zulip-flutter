// The Linux app's window and its own settings, as the Windows runner has
// them (windows/runner/flutter_window.cpp): the channels zulip/window
// (title, sounds, the urgency hint, the tray icon, starting at login, the
// More tab's desktop settings) and zulip/links (sign-in links the
// browser hands back), one instance at a time.
//
// The tray icon (libayatana-appindicator) and the sounds (libcanberra) are
// loaded when there, so the app runs without them: with no tray to come
// back from, closing the window ends the app.

#include "my_application.h"

#include <dlfcn.h>
#include <flutter_linux/flutter_linux.h>
#include <glib/gstdio.h>
#include <string.h>
#include <unistd.h>

#include <string>

#include "app_name.h"
#include "flutter/generated_plugin_registrant.h"

#define START_HIDDEN_ARG "--tray"

struct _MyApplication {
  GtkApplication parent_instance;
  GtkWindow* window;
  FlMethodChannel* window_channel;
  FlMethodChannel* links_channel;
  FlMethodChannel* clipboard_channel;
  gboolean start_hidden;
  gboolean close_to_tray;
  gboolean quitting;

  // The tray icon, when the desktop has a tray.
  gpointer indicator;
  gboolean tray_connected;
  GtkWidget* tray_open;
  GtkWidget* tray_quit;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Settings: a key file beside the app's other files in the user's config.

static gchar* settings_path() {
  return g_build_filename(g_get_user_config_dir(), APP_ID, "desktop.ini", nullptr);
}

static gboolean read_setting(const char* name, gboolean fallback) {
  g_autofree gchar* path = settings_path();
  g_autoptr(GKeyFile) file = g_key_file_new();
  if (!g_key_file_load_from_file(file, path, G_KEY_FILE_NONE, nullptr)) return fallback;
  g_autoptr(GError) error = nullptr;
  gboolean value = g_key_file_get_boolean(file, "desktop", name, &error);
  return error != nullptr ? fallback : value;
}

static void write_setting(const char* name, gboolean value) {
  g_autofree gchar* path = settings_path();
  g_autofree gchar* dir = g_path_get_dirname(path);
  g_mkdir_with_parents(dir, 0700);
  g_autoptr(GKeyFile) file = g_key_file_new();
  g_key_file_load_from_file(file, path, G_KEY_FILE_KEEP_COMMENTS, nullptr);
  g_key_file_set_boolean(file, "desktop", name, value);
  g_key_file_save_to_file(file, path, nullptr);
}

// The folder of the executable, where the app's data folder is.

static std::string exe_dir() {
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe == nullptr) return ".";
  g_autofree gchar* dir = g_path_get_dirname(exe);
  return dir;
}

// Starting at login: an autostart entry that starts the app in the tray.

static gchar* autostart_path() {
  return g_build_filename(g_get_user_config_dir(), "autostart", APP_ID ".desktop", nullptr);
}

static gboolean starts_at_login() {
  g_autofree gchar* path = autostart_path();
  return g_file_test(path, G_FILE_TEST_EXISTS);
}

static void set_starts_at_login(gboolean on) {
  g_autofree gchar* path = autostart_path();
  if (!on) {
    g_unlink(path);
    return;
  }
  // The packages' command when there is one, else this executable.
  g_autofree gchar* installed = g_find_program_in_path(APP_BINARY);
  g_autofree gchar* self = g_file_read_link("/proc/self/exe", nullptr);
  const gchar* exe = installed != nullptr ? installed : self;
  if (exe == nullptr) return;
  g_autofree gchar* dir = g_path_get_dirname(path);
  g_mkdir_with_parents(dir, 0700);
  g_autofree gchar* quoted = g_shell_quote(exe);
  g_autofree gchar* entry = g_strdup_printf(
      "[Desktop Entry]\nType=Application\nName=%s\nExec=%s " START_HIDDEN_ARG
      "\nIcon=%s\nTerminal=false\nX-GNOME-Autostart-enabled=true\n",
      APP_NAME, quoted, APP_ID);
  g_file_set_contents(path, entry, -1, nullptr);
}

// The tray icon, through libayatana-appindicator (or the older
// libappindicator), when the system has it.

typedef gpointer (*IndicatorNew)(const gchar*, const gchar*, int);
typedef void (*IndicatorSetStatus)(gpointer, int);
typedef void (*IndicatorSetMenu)(gpointer, GtkMenu*);
typedef void (*IndicatorSetTitle)(gpointer, const gchar*);

static struct {
  gboolean loaded;
  IndicatorNew create;
  IndicatorSetStatus set_status;
  IndicatorSetMenu set_menu;
  IndicatorSetTitle set_title;
} indicator_api;

static gboolean load_indicator() {
  if (indicator_api.loaded) return indicator_api.create != nullptr;
  indicator_api.loaded = TRUE;
  const char* names[] = {"libayatana-appindicator3.so.1", "libappindicator3.so.1"};
  for (const char* name : names) {
    void* lib = dlopen(name, RTLD_LAZY | RTLD_LOCAL);
    if (lib == nullptr) continue;
    indicator_api.create = reinterpret_cast<IndicatorNew>(dlsym(lib, "app_indicator_new"));
    indicator_api.set_status = reinterpret_cast<IndicatorSetStatus>(dlsym(lib, "app_indicator_set_status"));
    indicator_api.set_menu = reinterpret_cast<IndicatorSetMenu>(dlsym(lib, "app_indicator_set_menu"));
    indicator_api.set_title = reinterpret_cast<IndicatorSetTitle>(dlsym(lib, "app_indicator_set_title"));
    if (indicator_api.create && indicator_api.set_status && indicator_api.set_menu) return TRUE;
    indicator_api.create = nullptr;
  }
  return FALSE;
}

// The app's icon (or with suffix "-tray" the tray's, the outline in white
// like the panel's other icons): the icon theme's (installed by the
// packages), else the one in the app's data folder.
static std::string icon_name(const char* suffix = "") {
  std::string name = std::string(APP_ID) + suffix;
  if (gtk_icon_theme_has_icon(gtk_icon_theme_get_default(), name.c_str())) return name;
  std::string file = exe_dir() + "/data/" + name + ".png";
  return g_file_test(file.c_str(), G_FILE_TEST_EXISTS) ? file : name;
}

static void reveal(MyApplication* self) {
  if (self->window == nullptr) return;
  gtk_widget_show(GTK_WIDGET(self->window));
  gtk_window_deiconify(self->window);
  gtk_window_present(self->window);
}

static void on_tray_open(GtkMenuItem*, gpointer data) { reveal(MY_APPLICATION(data)); }

static void on_tray_quit(GtkMenuItem*, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  self->quitting = TRUE;
  g_application_quit(G_APPLICATION(self));
}

static void on_tray_connection(GObject*, gboolean connected, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  self->tray_connected = connected;
  // The tray went away with the window hidden in it: on screen again.
  if (!connected && self->window != nullptr && !gtk_widget_get_visible(GTK_WIDGET(self->window)) &&
      !self->start_hidden) {
    reveal(self);
  }
}

static void add_tray(MyApplication* self) {
  if (self->indicator != nullptr || !load_indicator()) return;
  std::string icon = icon_name("-tray");
  self->indicator = indicator_api.create(APP_ID, icon.c_str(), 1 /* COMMUNICATIONS */);
  if (self->indicator == nullptr) return;
  if (indicator_api.set_title != nullptr) indicator_api.set_title(self->indicator, APP_NAME);
  GtkWidget* menu = gtk_menu_new();
  self->tray_open = gtk_menu_item_new_with_label("Open");
  self->tray_quit = gtk_menu_item_new_with_label("Quit");
  g_signal_connect(self->tray_open, "activate", G_CALLBACK(on_tray_open), self);
  g_signal_connect(self->tray_quit, "activate", G_CALLBACK(on_tray_quit), self);
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), self->tray_open);
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), self->tray_quit);
  gtk_widget_show_all(menu);
  indicator_api.set_menu(self->indicator, GTK_MENU(menu));
  g_signal_connect(self->indicator, "connection-changed", G_CALLBACK(on_tray_connection), self);
  // Until the tray says otherwise, it is there (most desktops have one).
  self->tray_connected = TRUE;
  indicator_api.set_status(self->indicator, 1 /* ACTIVE */);
}

static void remove_tray(MyApplication* self) {
  if (self->indicator == nullptr) return;
  indicator_api.set_status(self->indicator, 0 /* PASSIVE */);
  g_object_unref(self->indicator);
  self->indicator = nullptr;
  self->tray_open = nullptr;
  self->tray_quit = nullptr;
  self->tray_connected = FALSE;
}

// Sounds, through libcanberra when the system has it.

typedef int (*CanberraCreate)(void**);
typedef int (*CanberraPlay)(void*, uint32_t, ...);

static void play_sound(const char* name) {
  static gboolean loaded = FALSE;
  static void* context = nullptr;
  static CanberraPlay play = nullptr;
  if (!loaded) {
    loaded = TRUE;
    void* lib = dlopen("libcanberra.so.0", RTLD_LAZY | RTLD_LOCAL);
    if (lib != nullptr) {
      auto create = reinterpret_cast<CanberraCreate>(dlsym(lib, "ca_context_create"));
      play = reinterpret_cast<CanberraPlay>(dlsym(lib, "ca_context_play"));
      if (create == nullptr || create(&context) != 0) context = nullptr;
    }
  }
  if (context == nullptr || play == nullptr) return;
  std::string file = exe_dir() + "/data/sounds/" + name + ".wav";
  if (!g_file_test(file.c_str(), G_FILE_TEST_EXISTS)) return;
  play(context, 0, "media.filename", file.c_str(), "media.role", "event", nullptr);
}

// The window channel.

static const gchar* string_in(FlValue* map, const char* key) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) return nullptr;
  FlValue* value = fl_value_lookup_string(map, key);
  return value != nullptr && fl_value_get_type(value) == FL_VALUE_TYPE_STRING ? fl_value_get_string(value) : nullptr;
}

static gboolean quit_later(gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  self->quitting = TRUE;
  g_application_quit(G_APPLICATION(self));
  return G_SOURCE_REMOVE;
}

// Rich text on the clipboard (lib/ui/rich_clipboard.dart): a message copied as its Markdown and its HTML;
// rich text to paste, as HTML.
typedef struct {
  gchar* text;
  gchar* html;
} RichClip;

enum { kRichText = 0, kRichHtml = 1 };

static void rich_clip_get(GtkClipboard*, GtkSelectionData* selection, guint info, gpointer data) {
  RichClip* clip = static_cast<RichClip*>(data);
  if (info == kRichHtml) {
    gtk_selection_data_set(selection, gtk_selection_data_get_target(selection), 8,
                           reinterpret_cast<const guchar*>(clip->html), strlen(clip->html));
  } else {
    gtk_selection_data_set_text(selection, clip->text, -1);
  }
}

static void rich_clip_clear(GtkClipboard*, gpointer data) {
  RichClip* clip = static_cast<RichClip*>(data);
  g_free(clip->text);
  g_free(clip->html);
  g_free(clip);
}

static void on_html_received(GtkClipboard*, GtkSelectionData* selection, gpointer data) {
  FlMethodCall* call = FL_METHOD_CALL(data);
  g_autoptr(FlValue) result = nullptr;
  gint length = 0;
  const guchar* bytes = selection != nullptr ? gtk_selection_data_get_data_with_length(selection, &length) : nullptr;
  if (bytes != nullptr && length > 0) {
    g_autofree gchar* html = nullptr;
    // Firefox and Chromium give UTF-16 with a byte order mark; others UTF-8.
    if (length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      html = g_convert(reinterpret_cast<const gchar*>(bytes + 2), length - 2, "UTF-8", "UTF-16LE", nullptr, nullptr, nullptr);
    } else {
      html = g_strndup(reinterpret_cast<const gchar*>(bytes), length);
    }
    if (html != nullptr && g_utf8_validate(html, -1, nullptr)) result = fl_value_new_string(html);
  }
  fl_method_call_respond_success(call, result, nullptr);
  g_object_unref(call);
}

static void on_clipboard_call(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  GtkClipboard* clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  if (strcmp(method, "writeRich") == 0) {
    auto argument = [args](const char* name) -> const gchar* {
      FlValue* value = args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP ? fl_value_lookup_string(args, name) : nullptr;
      return value != nullptr && fl_value_get_type(value) == FL_VALUE_TYPE_STRING ? fl_value_get_string(value) : "";
    };
    RichClip* clip = g_new0(RichClip, 1);
    clip->text = g_strdup(argument("text"));
    clip->html = g_strdup(argument("html"));
    static const GtkTargetEntry targets[] = {
        {const_cast<gchar*>("text/html"), 0, kRichHtml},
        {const_cast<gchar*>("UTF8_STRING"), 0, kRichText},
        {const_cast<gchar*>("text/plain;charset=utf-8"), 0, kRichText},
        {const_cast<gchar*>("TEXT"), 0, kRichText},
        {const_cast<gchar*>("STRING"), 0, kRichText},
        {const_cast<gchar*>("text/plain"), 0, kRichText},
    };
    if (gtk_clipboard_set_with_data(clipboard, targets, G_N_ELEMENTS(targets), rich_clip_get, rich_clip_clear, clip)) {
      fl_method_call_respond_success(call, nullptr, nullptr);
    } else {
      rich_clip_clear(nullptr, clip);
      fl_method_call_respond_error(call, "copy_failed", nullptr, nullptr, nullptr);
    }
  } else if (strcmp(method, "readHtml") == 0) {
    gtk_clipboard_request_contents(clipboard, gdk_atom_intern_static_string("text/html"), on_html_received,
                                   g_object_ref(call));
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

static void on_window_call(FlMethodChannel*, FlMethodCall* call, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  if (strcmp(method, "title") == 0) {
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_STRING && self->window != nullptr) {
      gtk_window_set_title(self->window, fl_value_get_string(args));
    }
  } else if (strcmp(method, "sound") == 0) {
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
      const gchar* name = fl_value_get_string(args);
      // One of the notification sounds, by its name: zulip_ and letters,
      // digits or _ only, so it names a file in data/sounds and nothing else.
      gboolean valid = g_str_has_prefix(name, "zulip_") && strlen(name) < 64;
      for (const gchar* c = name; valid && *c != '\0'; c++) {
        if (!g_ascii_islower(*c) && !g_ascii_isdigit(*c) && *c != '_') valid = FALSE;
      }
      if (valid) play_sound(name);
    }
  } else if (strcmp(method, "flash") == 0) {
    // Marked as wanting attention until it is brought to the front.
    if (self->window != nullptr && gtk_widget_get_visible(GTK_WIDGET(self->window)) &&
        !gtk_window_is_active(self->window)) {
      gtk_window_set_urgency_hint(self->window, TRUE);
    }
  } else if (strcmp(method, "quit") == 0) {
    // After the answer: the call returns before the window goes.
    g_idle_add(quit_later, self);
  } else if (strcmp(method, "show") == 0) {
    reveal(self);
  } else if (strcmp(method, "tray") == 0) {
    const gchar* open = string_in(args, "open");
    const gchar* quit = string_in(args, "quit");
    if (open != nullptr && self->tray_open != nullptr) gtk_menu_item_set_label(GTK_MENU_ITEM(self->tray_open), open);
    if (quit != nullptr && self->tray_quit != nullptr) gtk_menu_item_set_label(GTK_MENU_ITEM(self->tray_quit), quit);
  } else if (strcmp(method, "settings") == 0) {
    g_autoptr(FlValue) result = fl_value_new_map();
    fl_value_set_string_take(result, "closeToTray", fl_value_new_bool(self->close_to_tray));
    fl_value_set_string_take(result, "startup", fl_value_new_bool(starts_at_login()));
    fl_value_set_string_take(result, "notifications", fl_value_new_bool(read_setting("notifications", TRUE)));
    fl_value_set_string_take(result, "notifyWhileActive",
                             fl_value_new_bool(read_setting("notifyWhileActive", FALSE)));
    fl_method_call_respond_success(call, result, nullptr);
    return;
  } else if (strcmp(method, "set") == 0) {
    const gchar* name = string_in(args, "name");
    FlValue* value = args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP
                         ? fl_value_lookup_string(args, "value")
                         : nullptr;
    if (name == nullptr || value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_BOOL) {
      fl_method_call_respond_error(call, "bad-arguments", nullptr, nullptr, nullptr);
      return;
    }
    gboolean on = fl_value_get_bool(value);
    if (strcmp(name, "closeToTray") == 0) {
      self->close_to_tray = on;
      write_setting("closeToTray", on);
      if (on) {
        add_tray(self);
      } else {
        remove_tray(self);
        // No tray to come back from: on screen.
        reveal(self);
      }
    } else if (strcmp(name, "startup") == 0) {
      set_starts_at_login(on);
    } else if (strcmp(name, "notifications") == 0) {
      write_setting("notifications", on);
    } else if (strcmp(name, "notifyWhileActive") == 0) {
      write_setting("notifyWhileActive", on);
    }
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, nullptr, nullptr);
}

// The window.

// Closing hides it in the tray while there is one; else the app ends.
static gboolean on_delete(GtkWidget* widget, GdkEvent*, gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  if (!self->quitting && self->close_to_tray && self->indicator != nullptr && self->tray_connected) {
    gtk_widget_hide(widget);
    return TRUE;
  }
  return FALSE;
}

static gboolean on_focus_in(GtkWidget* widget, GdkEvent*, gpointer) {
  gtk_window_set_urgency_hint(GTK_WINDOW(widget), FALSE);
  return FALSE;
}

static gboolean show_if_no_tray(gpointer data) {
  MyApplication* self = MY_APPLICATION(data);
  self->start_hidden = FALSE;
  // Started at login with no tray to wait in: minimized instead.
  if (self->window != nullptr && !(self->indicator != nullptr && self->tray_connected)) {
    gtk_window_iconify(self->window);
    gtk_widget_show(GTK_WIDGET(self->window));
  }
  return G_SOURCE_REMOVE;
}

// Called when the first Flutter frame is ready.
static void first_frame_cb(MyApplication* self, FlView*) {
  if (self->start_hidden) {
    g_timeout_add_seconds(3, show_if_no_tray, self);
    return;
  }
  gtk_widget_show(GTK_WIDGET(self->window));
}

static void create_window(MyApplication* self) {
  GtkWindow* window = GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(self)));
  self->window = window;
  gtk_window_set_default_size(window, 1100, 760);
  gtk_window_set_title(window, APP_NAME);
  std::string icon = icon_name();
  if (icon == APP_ID) {
    gtk_window_set_icon_name(window, APP_ID);
  } else {
    gtk_window_set_icon_from_file(window, icon.c_str(), nullptr);
  }
  g_signal_connect(window, "delete-event", G_CALLBACK(on_delete), self);
  g_signal_connect(window, "focus-in-event", G_CALLBACK(on_focus_in), self);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#ffffff");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb), self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlPluginRegistrar) registrar =
      fl_plugin_registry_get_registrar_for_plugin(FL_PLUGIN_REGISTRY(view), "ZulipWindow");
  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->window_channel = fl_method_channel_new(messenger, "zulip/window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->window_channel, on_window_call, self, nullptr);
  self->links_channel = fl_method_channel_new(messenger, "zulip/links", FL_METHOD_CODEC(codec));
  self->clipboard_channel = fl_method_channel_new(messenger, "zulip/clipboard", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->clipboard_channel, on_clipboard_call, self, nullptr);

  self->close_to_tray = read_setting("closeToTray", TRUE);
  if (self->close_to_tray) add_tray(self);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// A sign-in link the browser handed to the app (its own scheme, or the
// Zulip login scheme).
static gboolean is_link(const gchar* arg) {
  for (const char* scheme : {APP_ID, APP_LOGIN_SCHEME}) {
    size_t length = strlen(scheme);
    if (g_ascii_strncasecmp(arg, scheme, length) == 0 && arg[length] == ':') return TRUE;
  }
  return FALSE;
}

// Every start, this instance's or another's (which then ends): the window,
// in the tray if started at login, and a link if there is one.
static int my_application_command_line(GApplication* application, GApplicationCommandLine* command_line) {
  MyApplication* self = MY_APPLICATION(application);
  gint argc = 0;
  g_auto(GStrv) argv = g_application_command_line_get_arguments(command_line, &argc);
  gboolean hidden = FALSE;
  const gchar* link = nullptr;
  for (gint i = 1; i < argc; i++) {
    if (strcmp(argv[i], START_HIDDEN_ARG) == 0) {
      hidden = TRUE;
    } else if (is_link(argv[i])) {
      link = argv[i];
    }
  }
  if (self->window == nullptr) {
    self->start_hidden = hidden && link == nullptr;
    create_window(self);
  } else if (!hidden) {
    reveal(self);
  }
  if (link != nullptr && self->links_channel != nullptr) {
    fl_method_channel_invoke_method(self->links_channel, "link", fl_value_new_string(link), nullptr, nullptr,
                                    nullptr);
    reveal(self);
  }
  return 0;
}

static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->window == nullptr) {
    create_window(self);
  } else {
    reveal(self);
  }
}

static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
  // Starting at login is on at first; after that, as the user leaves it.
  if (!read_setting("startupDefaulted", FALSE)) {
    set_starts_at_login(TRUE);
    write_setting("startupDefaulted", TRUE);
  } else if (starts_at_login()) {
    // Points at this executable, wherever it is now.
    set_starts_at_login(TRUE);
  }
}

static void my_application_shutdown(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  remove_tray(self);
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_object(&self->window_channel);
  g_clear_object(&self->links_channel);
  g_clear_object(&self->clipboard_channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->command_line = my_application_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication*) {}

MyApplication* my_application_new() {
  // The program's name is the application's ID, so the desktop matches
  // the window to the app's .desktop file.
  g_set_prgname(APPLICATION_ID);
  return MY_APPLICATION(g_object_new(my_application_get_type(), "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_HANDLES_COMMAND_LINE, nullptr));
}
