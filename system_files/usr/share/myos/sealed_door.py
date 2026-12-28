"""A way to the screen for programs that we do not trust. Used by arch-box.py.

A program that may talk to the desktop directly can also take pictures of the screen, read what was copied, and type for you, for example into
a terminal. The desktop (niri) offers a second kind of connection without all that, which Flatpak uses too: "security-context-v1". Whoever
comes through this door can only show windows. This speaks the few words of the Wayland protocol that are needed, so no library has to be here.
"""
import os
import socket
import struct

MANAGER = "wp_security_context_manager_v1"


def text(value):
    raw = value.encode() + b"\0"
    return struct.pack("<I", len(raw)) + raw + b"\0" * (-len(raw) % 4)


def message(thing, number, data=b""):
    return struct.pack("<IHH", thing, number, 8 + len(data)) + data


def answers(connection):
    """Everything the desktop says until it has seen the last question: (thing, number, data)."""
    data = b""
    while True:
        while len(data) >= 8:
            thing, number, size = struct.unpack_from("<IHH", data)
            if size < 8:
                raise OSError("The desktop said something odd.")
            if len(data) < size:
                break
            yield thing, number, data[8:size]
            data = data[size:]
        more = connection.recv(65536)
        if not more:
            raise OSError("The desktop closed the connection.")
        data += more


def until(connection, thing):
    """Waits for the answer to "are you done?" (a wl_callback)."""
    said = []
    for who, number, data in answers(connection):
        if who == 1 and number == 0:
            raise OSError("The desktop refused: " + data[12:].split(b"\0")[0].decode(errors="replace"))
        if who == thing:
            return said
        said.append((who, number, data))
    return said


def label(kind):
    """The next socket belongs to the box, so that SELinux lets the program in the box use it. None: back to normal."""
    try:
        f = os.open("/proc/thread-self/attr/sockcreate", os.O_WRONLY | os.O_CLOEXEC)
    except OSError:
        return
    try:
        os.write(f, (kind or "").encode())  # writing nothing is what takes it back, so it has to be really written
    except OSError:
        pass
    finally:
        os.close(f)


def make(place, app, desktop=None):
    """Opens the door at this path. It stays open as long as the returned number (of an open file) does."""
    desktop = desktop or os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ.get("WAYLAND_DISPLAY") or "wayland-0")
    if os.path.lexists(place):
        os.unlink(place)
    connection = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM | socket.SOCK_CLOEXEC)  # ours, so it comes before the label
    label("system_u:system_r:container_t:s0")
    try:
        door = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM | socket.SOCK_CLOEXEC)
    except OSError:
        label(None)
        door = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM | socket.SOCK_CLOEXEC)
    label(None)
    keep, close = os.pipe2(os.O_CLOEXEC)
    with door, connection:
        door.bind(place)
        door.listen(128)
        connection.settimeout(10)
        connection.connect(desktop)
        connection.sendall(message(1, 1, struct.pack("<I", 2)) + message(1, 0, struct.pack("<I", 3)))
        for who, number, data in until(connection, 3):
            if who == 2 and number == 0:
                name, length = struct.unpack_from("<II", data)
                if data[8:8 + length - 1] == MANAGER.encode():
                    break
        else:
            raise OSError("This desktop has no closed door.")
        connection.sendall(message(2, 0, struct.pack("<I", name) + text(MANAGER) + struct.pack("<II", 1, 4)))
        socket.send_fds(connection, [message(4, 1, struct.pack("<I", 5))], [door.fileno(), close])
        connection.sendall(message(5, 1, text("org.myos.arch")) + message(5, 2, text(app)) + message(5, 3, text(str(os.getpid()))) + message(5, 4)
                           + message(1, 0, struct.pack("<I", 6)))
        until(connection, 6)
    os.close(close)
    return keep
