# Gives another address a name on the local network, the way a real printer does it. Stays until it is stopped.
# Usage: pretend-name.py NAME.local ADDRESS
import sys
from gi.repository import Gio, GLib

bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
def ask(path, interface, method, values=None, answer=None):
    return bus.call_sync("org.freedesktop.Avahi", path, f"org.freedesktop.Avahi.{interface}", method, values,
                         GLib.VariantType(answer) if answer else None, 0, 10000, None)

group = ask("/", "Server", "EntryGroupNew", answer="(o)")[0]
# -1: on every network, for old and new addresses. 16: the address may have other names too.
ask(group, "EntryGroup", "AddAddress", GLib.Variant("(iiuss)", (-1, -1, 16, sys.argv[1], sys.argv[2])))
ask(group, "EntryGroup", "Commit")
print(f"{sys.argv[1]} is {sys.argv[2]} now", flush=True)
GLib.MainLoop().run()
