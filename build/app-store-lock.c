// Keeps the app store from freezing.
//
// Bazaar 0.10.2 (src/bz-content-provider.c, input_files_changed) holds a lock while it says what happens after a
// small job. When that job is done already, "what happens after" runs at once, in the same place, and wants the same
// lock. So the store waits for itself, forever: no window at all, or a window that no longer reacts. Seen in 1 of 24
// starts. This file is loaded into the store alone. When the store asks for a lock that the very same thread holds
// already, waiting could never end, so it may go on. Every other lock works as before.
//
// Remove this file once their code no longer holds the lock there. The test "Store starts" shows whether it is needed.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <link.h>
#include <stdint.h>
#include <string.h>

typedef void Lock; // GMutex
static void (*glib_lock)(Lock *), (*glib_unlock)(Lock *);
static int (*glib_try)(Lock *);
static uintptr_t from, to; // where the store's own code lies. Locks of the libraries are none of our business.

// The locks that this thread holds, and how many times.
static __thread struct { Lock *lock; unsigned times; } held[32];
static __thread unsigned count;

static int first_part(struct dl_phdr_info *info, size_t size, void *data) {
    (void)size, (void)data;
    for (int i = 0; i < info->dlpi_phnum; i++) {
        const ElfW(Phdr) *part = &info->dlpi_phdr[i];
        if (part->p_type == PT_LOAD && part->p_flags & PF_X) {
            from = info->dlpi_addr + part->p_vaddr;
            to = from + part->p_memsz;
        }
    }
    return 1; // the first one is the program itself, the rest are its libraries
}

__attribute__((constructor)) static void find(void) {
    if (!strcmp(program_invocation_short_name, "bazaar"))
        dl_iterate_phdr(first_part, NULL);
    // ISO C has no way to turn what dlsym gives into a function. This is the one that POSIX names.
    *(void **)&glib_try = dlsym(RTLD_NEXT, "g_mutex_trylock");
    *(void **)&glib_unlock = dlsym(RTLD_NEXT, "g_mutex_unlock");
    *(void **)&glib_lock = dlsym(RTLD_NEXT, "g_mutex_lock");
}

static int place(const Lock *lock) {
    for (unsigned i = 0; i < count; i++)
        if (held[i].lock == lock)
            return (int)i;
    return -1;
}

__attribute__((visibility("default"))) void g_mutex_lock(Lock *lock) {
    if (!glib_lock)
        find();
    uintptr_t caller = (uintptr_t)__builtin_return_address(0);
    if (caller < from || caller >= to) {
        glib_lock(lock);
        return;
    }
    int i = place(lock);
    if (!glib_try(lock)) {
        if (i >= 0) { // this thread has it already
            held[i].times++;
            return;
        }
        glib_lock(lock);
    }
    if (i < 0 && count < sizeof held / sizeof *held)
        held[i = (int)count++].lock = lock;
    if (i >= 0)
        held[i].times = 1;
}

__attribute__((visibility("default"))) void g_mutex_unlock(Lock *lock) {
    if (!glib_lock)
        find();
    int i = place(lock);
    if (i >= 0) {
        if (--held[i].times > 0)
            return;
        held[i] = held[--count];
    }
    glib_unlock(lock);
}
