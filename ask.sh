dnf -y -q install --setopt=install_weak_deps=False gcc pkgconf-pkg-config gtk3-devel Thunar-devel 2>&1 | tail -3
cat >/tmp/x.c <<'CODE'
// An addition to the file manager. Apps from the app store are sealed: they cannot open a file just because someone drags it
// onto them. The system can hand over exactly the dragged files, and Firefox and others ask for that. The file manager does not
// offer it, so a picture dragged onto a web page did nothing. This adds the missing offer to the list of offers. GTK does the
// rest when a file is really dropped: the app gets those files and nothing else.
#include <gtk/gtk.h>
#include <thunarx/thunarx.h>

static gboolean on_press(GSignalInvocationHint *hint, guint count, const GValue *values, gpointer data)
{
    GtkWidget *widget = g_value_get_object(&values[0]);
    GtkTargetList *offers = gtk_drag_source_get_target_list(widget);
    guint number, other;

    (void)hint; (void)count; (void)data;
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
}

G_MODULE_EXPORT void thunar_extension_shutdown(void) {}

G_MODULE_EXPORT void thunar_extension_list_types(const GType **types, gint *count)
{
    *types = NULL;
    *count = 0;
}
CODE
gcc -O2 -Wall -Wextra -Werror -fstack-protector-strong -D_FORTIFY_SOURCE=3 -shared -fPIC -Wl,-z,relro,-z,now $(pkg-config --cflags thunarx-3 gtk+-3.0) /tmp/x.c -o /tmp/x.so $(pkg-config --libs thunarx-3 gtk+-3.0) && ls -la /tmp/x.so; ls /usr/lib64/thunarx-3; rpm -q Thunar Thunar-devel
