"""Ways to the screen and to sound for programs that we do not trust. Used by arch-box.py.

A program that may talk to the desktop directly can also take pictures of the screen, read what was copied, and type for you, for example into
a terminal. The desktop (niri) offers a second kind of connection without all that, which Flatpak uses too: "security-context-v1". Whoever
comes through this door can only show windows. This speaks the few words of the Wayland protocol that are needed, so no library has to be here.

Sound is the same story. The sound service (PipeWire, in the language of PulseAudio) also loads "modules" when it is asked to, and one kind of them
is a file with code. A program could put such a file into its shared folder and have it run outside its box. So everything it says goes through
here, and only playing, recording, and what belongs to that gets passed on.
"""
import os
import socket
import struct
import threading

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


def listen(place):
    """A socket at this path that the program in the box may talk to."""
    if os.path.lexists(place):
        os.unlink(place)
    label("system_u:system_r:container_t:s0")
    try:
        door = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM | socket.SOCK_CLOEXEC)
    except OSError:
        label(None)
        door = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM | socket.SOCK_CLOEXEC)
    label(None)
    door.bind(place)
    door.listen(128)
    return door


def make(place, app, desktop=None):
    """Opens the door at this path. It stays open as long as the returned number (of an open file) does."""
    desktop = desktop or os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ.get("WAYLAND_DISPLAY") or "wayland-0")
    keep, close = os.pipe2(os.O_CLOEXEC)
    with listen(place) as door, socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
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


# --- sound ---

# What a program that plays or records needs, by the numbers in PipeWire's module-protocol-pulse/commands.h. Everything else is refused: loading
# modules, changing the settings of the sound card, ending or listing what others play, and whatever gets added one day.
SOUND = {number for first, last in ((0, 18), (20, 24), (29, 29), (31, 31), (35, 35), (37, 37), (41, 43), (46, 47), (57, 60), (67, 69), (72, 75), (80, 85), (88, 89), (98, 99))
         for number in range(first, last + 1)}
CONTROL, NO_ACCESS = 0xFFFFFFFF, 1


def exactly(connection, size):
    data = bytearray()
    while len(data) < size:
        more = connection.recv(size - len(data))
        if not more:
            raise EOFError
        data += more
    return bytes(data)


def pass_on(program, service, answer):
    """From the program to the sound service, one parcel after the other. Sound itself is not looked at, only commands are."""
    while True:
        head = exactly(program, 20)
        size, channel, _, _, _ = struct.unpack(">5I", head)
        if channel != CONTROL:
            if size > 16 << 20:
                raise EOFError
            service.sendall(head)
            while size:
                part = exactly(program, min(size, 65536))
                service.sendall(part)
                size -= len(part)
            continue
        if not 10 <= size <= 1 << 20:
            raise EOFError
        said = exactly(program, size)
        kind, number, kind2, tag = struct.unpack_from(">cIcI", said)
        if kind != b"L" or kind2 != b"L":
            raise EOFError
        if number in SOUND:
            service.sendall(head + said)
        else:
            no = struct.pack(">cIcIcI", b"L", 0, b"L", tag, b"L", NO_ACCESS)
            answer(struct.pack(">5I", len(no), CONTROL, 0, 0, 0) + no)


def bring_back(service, program, answer):
    """From the sound service to the program, whole parcels, so that a refusal of ours never lands in the middle of one."""
    while True:
        head = exactly(service, 20)
        answer(head + exactly(service, struct.unpack_from(">I", head)[0]))


def sound(place, service_at):
    """Opens a way to the sound service at this path, for as long as this program runs."""
    door = listen(place)

    def one(program):
        lock = threading.Lock()

        def answer(data):
            with lock:
                program.sendall(data)

        with program, socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as service:
            try:
                service.connect(service_at)
            except OSError:
                return

            def run(what, *args):
                try:
                    what(*args)
                except (EOFError, OSError, struct.error):
                    pass
                for each in (program, service):  # when one side is gone, so is the other
                    try:
                        each.shutdown(socket.SHUT_RDWR)
                    except OSError:
                        pass

            back = threading.Thread(target=run, args=(bring_back, service, program, answer), daemon=True)
            back.start()
            run(pass_on, program, service, answer)
            back.join()

    def wait():
        while True:
            try:
                program, _ = door.accept()
            except OSError:
                return
            threading.Thread(target=one, args=(program,), daemon=True).start()

    threading.Thread(target=wait, daemon=True).start()
    return door
