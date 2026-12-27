// Opens the app menu when the Windows key is tapped alone, as people know it from Windows.
//
// The window manager only knows "Windows key + something". So this program looks at the keyboards, and when the
// Windows key goes down and up with nothing else in between, it presses a key that no keyboard has ("Launch9").
// niri/defaults.kdl opens the app menu with that key.
//
// It has to see every key for this. So it remembers none of them, writes nothing down, and myos-windows-key.service
// takes away everything it could pass them on with: the network, all files and all other programs.
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/epoll.h>
#include <sys/inotify.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

#define NAME "Windows key alone"
#define SPARE_KEY KEY_F18 // the desktop calls it XF86Launch9
#define LONGEST_TAP 1.0   // seconds. Someone who holds it longer changed their mind

#define HAS(bits, n) (bits[(n) / 8] >> ((n) % 8) & 1)
#define SET(bits, n) (bits[(n) / 8] |= 1 << ((n) % 8))

static int waiting, spare;
static bool alone;
static double since;

static void press(int value) {
    struct input_event events[2] = {{.type = EV_KEY, .code = SPARE_KEY, .value = value}, {.type = EV_SYN, .code = SYN_REPORT}};
    if (write(spare, events, sizeof events) != sizeof events) { perror("The spare key"); exit(1); }
}

static void only_these(int fd, int type, const unsigned char *codes, size_t size) {
    struct input_mask mask = {.type = type, .codes_size = size, .codes_ptr = (unsigned long)codes};
    ioctl(fd, EVIOCSMASK, &mask);
}

static void add(const char *file) {
    if (strncmp(file, "event", 5) != 0) return;
    char path[300];
    snprintf(path, sizeof path, "/dev/input/%s", file);
    int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return;
    char name[80] = "";
    unsigned char keys[KEY_MAX / 8 + 1] = {0};
    ioctl(fd, EVIOCGNAME(sizeof name - 1), name);
    ioctl(fd, EVIOCGBIT(EV_KEY, sizeof keys), keys);
    // Keyboards, and mice, because "Windows key + drag" moves a window.
    if (strcmp(name, NAME) == 0 || !(HAS(keys, KEY_LEFTMETA) || HAS(keys, KEY_RIGHTMETA) || HAS(keys, BTN_LEFT))) { close(fd); return; }
    // The kernel wakes us only for keys, buttons and the wheel, not for every move of the mouse.
    unsigned char none[KEY_MAX / 8 + 1] = {0}, wheel[REL_MAX / 8 + 1] = {0};
    SET(wheel, REL_WHEEL); SET(wheel, REL_HWHEEL);
    only_these(fd, EV_REL, wheel, sizeof wheel);
    only_these(fd, EV_ABS, none, ABS_MAX / 8 + 1);
    only_these(fd, EV_MSC, none, MSC_MAX / 8 + 1);
    int clock = CLOCK_MONOTONIC;
    ioctl(fd, EVIOCSCLOCKID, &clock);
    struct epoll_event event = {.events = EPOLLIN, .data.fd = fd};
    if (epoll_ctl(waiting, EPOLL_CTL_ADD, fd, &event) != 0) close(fd);
}

static bool is_windows_key(int code) { return code == KEY_LEFTMETA || code == KEY_RIGHTMETA; }

static bool others_are_down(int fd) {
    unsigned char down[KEY_MAX / 8 + 1] = {0};
    ioctl(fd, EVIOCGKEY(sizeof down), down);
    for (int code = 0; code <= KEY_MAX; code++)
        if (HAS(down, code) && !is_windows_key(code)) return true;
    return false;
}

static void look(int fd) {
    struct input_event events[32];
    ssize_t got = read(fd, events, sizeof events);
    if (got <= 0) {
        if (got < 0 && (errno == EAGAIN || errno == EINTR)) return;
        close(fd); // unplugged
        alone = false;
        return;
    }
    for (size_t i = 0; i < got / sizeof *events; i++) {
        const struct input_event *event = &events[i];
        double now = event->input_event_sec + event->input_event_usec / 1e6;
        if (event->type == EV_REL || (event->type == EV_SYN && event->code == SYN_DROPPED)) alone = false;
        if (event->type != EV_KEY) continue;
        if (event->value == 1) { // down
            alone = is_windows_key(event->code) && !others_are_down(fd);
            since = now;
        } else if (event->value == 0 && is_windows_key(event->code)) { // up
            if (alone && now - since <= LONGEST_TAP) { press(1); press(0); }
            alone = false;
        }
    }
}

int main(void) {
    waiting = epoll_create1(EPOLL_CLOEXEC);
    spare = open("/dev/uinput", O_WRONLY | O_CLOEXEC);
    struct uinput_setup setup = {.id = {.bustype = BUS_VIRTUAL, .vendor = 1, .product = 1}, .name = NAME};
    if (spare < 0 || ioctl(spare, UI_SET_EVBIT, EV_KEY) || ioctl(spare, UI_SET_KEYBIT, SPARE_KEY) ||
        ioctl(spare, UI_DEV_SETUP, &setup) || ioctl(spare, UI_DEV_CREATE)) { perror("/dev/uinput"); return 1; }

    int folder = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    if (inotify_add_watch(folder, "/dev/input", IN_CREATE) < 0) { perror("/dev/input"); return 1; }
    struct epoll_event event = {.events = EPOLLIN, .data.fd = folder};
    epoll_ctl(waiting, EPOLL_CTL_ADD, folder, &event);
    DIR *all = opendir("/dev/input");
    for (struct dirent *entry; all && (entry = readdir(all));) add(entry->d_name);
    if (all) closedir(all);

    for (;;) {
        struct epoll_event ready[8];
        int count = epoll_wait(waiting, ready, 8, -1);
        if (count < 0 && errno != EINTR) { perror("epoll"); return 1; }
        for (int i = 0; i < count; i++) {
            if (ready[i].data.fd != folder) { look(ready[i].data.fd); continue; }
            char buffer[4096] __attribute__((aligned(__alignof__(struct inotify_event))));
            ssize_t got = read(folder, buffer, sizeof buffer);
            for (char *at = buffer; got > 0 && at < buffer + got;) {
                const struct inotify_event *news = (const struct inotify_event *)at;
                if (news->len) add(news->name);
                at += sizeof *news + news->len;
            }
        }
    }
}
