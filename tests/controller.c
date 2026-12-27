// Asks for the first controller the way most Windows games do (XInput), and writes down whether A gets pressed.
#include <stdio.h>
#include <windows.h>

typedef struct { DWORD packet; struct { WORD buttons; BYTE lt, rt; SHORT lx, ly, rx, ry; } pad; } state;
typedef DWORD(WINAPI *get_state)(DWORD, state *);

int WINAPI WinMain(HINSTANCE a, HINSTANCE b, LPSTR file, int d) {
    (void)a; (void)b; (void)d;
    FILE *out = fopen(file, "w");
    HMODULE lib = LoadLibraryA("xinput1_4.dll");
    get_state get = lib ? (get_state)(void *)GetProcAddress(lib, "XInputGetState") : NULL;
    if (!out || !get) return 1;
    int found = 0, pressed = 0, released = 0;
    for (int i = 0; i < 600 && !(pressed && released); i++) {
        state now = {0};
        if (get(0, &now) == ERROR_SUCCESS) {
            found = 1;
            if (now.pad.buttons & 0x1000) pressed = 1; else if (pressed) released = 1;
        }
        Sleep(50);
    }
    fprintf(out, "controller=%s\na=%s\nend\n", found ? "found" : "MISSING", pressed && released ? "pressed" : "NEVER PRESSED");
    fclose(out);
    return 0;
}
