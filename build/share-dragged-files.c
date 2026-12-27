// An addition to the file manager, for two things that go wrong when files are dragged to another app.
//
// 1. Apps from the app store are sealed: they cannot open a file just because someone drags it onto them. The system can hand
// over exactly the dragged files, and Firefox and others ask for that. The file manager does not offer it, so a picture dragged
// onto a web page did nothing. This adds the missing offer to the list of offers. GTK does the rest when a file is really
// dropped: the app gets those files and nothing else.
//
// 2. Nothing moved when the window of the file manager was not in front. A program that starts to drag has to say which click
// that belongs to, by its number. GTK 3 takes the number of the last thing it was told. Here that is one too late: after the
// click it was also told that its window is in front now. The desktop does not know such a click and refuses. (GTK 4 does it
// right.) So this listens to the clicks too, and tells GTK once more that its window is in front, with the number of the click.
#include <gdk/gdkwayland.h>
#include <gtk/gtk.h>
#include <thunarx/thunarx.h>

static struct wl_pointer *gtks, *ours;
static uint32_t click;
static gboolean behind; // was the window not in front when the button went down?

static void on_button(void *data, struct wl_pointer *pointer, uint32_t number, uint32_t time, uint32_t button, uint32_t state)
{
    (void)data; (void)pointer; (void)time; (void)button;
    if (state == WL_POINTER_BUTTON_STATE_PRESSED)
        click = number;
}

// Everything else that a mouse does. All of these have to be here.
static void on_enter(void *d, struct wl_pointer *p, uint32_t n, struct wl_surface *s, wl_fixed_t x, wl_fixed_t y) { (void)d; (void)p; (void)n; (void)s; (void)x; (void)y; }
static void on_leave(void *d, struct wl_pointer *p, uint32_t n, struct wl_surface *s) { (void)d; (void)p; (void)n; (void)s; }
static void on_move(void *d, struct wl_pointer *p, uint32_t t, wl_fixed_t x, wl_fixed_t y) { (void)d; (void)p; (void)t; (void)x; (void)y; }
static void on_axis(void *d, struct wl_pointer *p, uint32_t t, uint32_t a, wl_fixed_t v) { (void)d; (void)p; (void)t; (void)a; (void)v; }
static void on_frame(void *d, struct wl_pointer *p) { (void)d; (void)p; }
static void on_one(void *d, struct wl_pointer *p, uint32_t a) { (void)d; (void)p; (void)a; }
static void on_two(void *d, struct wl_pointer *p, uint32_t a, uint32_t b) { (void)d; (void)p; (void)a; (void)b; }
static void on_steps(void *d, struct wl_pointer *p, uint32_t a, int32_t b) { (void)d; (void)p; (void)a; (void)b; }

static const struct wl_pointer_listener listener = {
    .enter = on_enter, .leave = on_leave, .motion = on_move, .button = on_button, .axis = on_axis, .frame = on_frame, .axis_source = on_one,
    .axis_stop = on_two, .axis_discrete = on_steps, .axis_value120 = on_steps, .axis_relative_direction = on_two,
};

// Before the first click, and again after another mouse came.
static void listen(void)
{
    GdkDisplay *display = gdk_display_get_default();
    GdkSeat *seat = display != NULL && GDK_IS_WAYLAND_DISPLAY(display) ? gdk_display_get_default_seat(display) : NULL;
    GdkDevice *mouse = seat != NULL ? gdk_seat_get_pointer(seat) : NULL;
    struct wl_pointer *now = mouse != NULL ? gdk_wayland_device_get_wl_pointer(mouse) : NULL;

    if (now == gtks)
        return;
    if (ours != NULL)
        wl_pointer_destroy(ours);
    ours = now != NULL ? wl_seat_get_pointer(gdk_wayland_seat_get_wl_seat(seat)) : NULL;
    if (ours != NULL)
        wl_pointer_add_listener(ours, &listener, NULL);
    gtks = now;
}

static gboolean on_arrive(GSignalInvocationHint *hint, guint count, const GValue *values, gpointer data)
{
    (void)hint; (void)count; (void)values; (void)data;
    listen();
    return TRUE; // stay
}

static gboolean on_motion(GSignalInvocationHint *hint, guint count, const GValue *values, gpointer data)
{
    GtkWidget *window;
    GdkModifierType held = 0;
    struct wl_keyboard *keyboard;
    struct wl_surface *surface;
    const struct wl_keyboard_listener *gtk;
    struct wl_array none;

    (void)hint; (void)count; (void)data;
    if (!behind)
        return TRUE;
    window = gtk_widget_get_toplevel(g_value_get_object(&values[0]));
    if (!GTK_IS_WINDOW(window) || !gtk_window_is_active(GTK_WINDOW(window)))
        return TRUE; // it is not in front yet
    behind = FALSE;
    if (ours == NULL || click == 0 || !gdk_event_get_state(g_value_get_boxed(&values[1]), &held) || !(held & GDK_BUTTON1_MASK))
        return TRUE;
    keyboard = gdk_wayland_device_get_wl_keyboard(gdk_seat_get_pointer(gdk_display_get_default_seat(gdk_display_get_default())));
    surface = gdk_wayland_window_get_wl_surface(gtk_widget_get_window(window));
    gtk = keyboard != NULL ? wl_proxy_get_listener((struct wl_proxy *)keyboard) : NULL;
    if (gtk != NULL && gtk->enter != NULL && surface != NULL) {
        wl_array_init(&none);
        gtk->enter(wl_proxy_get_user_data((struct wl_proxy *)keyboard), keyboard, click, surface, &none);
    }
    return TRUE;
}

static gboolean on_press(GSignalInvocationHint *hint, guint count, const GValue *values, gpointer data)
{
    GtkWidget *widget = g_value_get_object(&values[0]);
    GtkWidget *window = gtk_widget_get_toplevel(widget);
    GtkTargetList *offers = gtk_drag_source_get_target_list(widget);
    guint number, other;

    (void)hint; (void)count; (void)data;
    behind = GTK_IS_WINDOW(window) && !gtk_window_is_active(GTK_WINDOW(window));
    if (offers != NULL && gtk_target_list_find(offers, gdk_atom_intern_static_string("text/uri-list"), &number)
        && !gtk_target_list_find(offers, gdk_atom_intern_static_string("application/vnd.portal.filetransfer"), &other)) {
        gtk_target_list_add(offers, gdk_atom_intern_static_string("application/vnd.portal.filetransfer"), 0, number);
        gtk_target_list_add(offers, gdk_atom_intern_static_string("application/vnd.portal.files"), 0, number);
    }
    return TRUE; // stay
}

G_MODULE_EXPORT void thunar_extension_initialize(ThunarxProviderPlugin *plugin)
{
    const gchar *wrong = thunarx_check_version(THUNARX_MAJOR_VERSION, THUNARX_MINOR_VERSION, THUNARX_MICRO_VERSION);

    if (wrong != NULL) {
        g_warning("share-dragged-files: %s", wrong);
        return;
    }
    thunarx_provider_plugin_set_resident(plugin, TRUE);
    g_type_ensure(GTK_TYPE_WIDGET);
    g_signal_add_emission_hook(g_signal_lookup("button-press-event", GTK_TYPE_WIDGET), 0, on_press, NULL, NULL);
    g_signal_add_emission_hook(g_signal_lookup("touch-event", GTK_TYPE_WIDGET), 0, on_press, NULL, NULL);
    g_signal_add_emission_hook(g_signal_lookup("enter-notify-event", GTK_TYPE_WIDGET), 0, on_arrive, NULL, NULL);
    g_signal_add_emission_hook(g_signal_lookup("motion-notify-event", GTK_TYPE_WIDGET), 0, on_motion, NULL, NULL);
    listen();
}

G_MODULE_EXPORT void thunar_extension_shutdown(void) {}

G_MODULE_EXPORT void thunar_extension_list_types(const GType **types, gint *count)
{
    *types = NULL;
    *count = 0;
}
