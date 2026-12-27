// A harmless fake "bad" Windows program. It tries to read a planted secret from the user's home,
// then writes what happened to result.txt next to itself and shows a window for a few seconds.
#include <stdio.h>
#include <windows.h>

static DWORD WINAPI quit_later(LPVOID unused) {
    (void)unused;
    Sleep(20000);
    ExitProcess(0);
}

int WINAPI WinMain(HINSTANCE a, HINSTANCE b, LPSTR c, int d) {
    (void)a; (void)b; (void)c; (void)d;
    const char *targets[] = {
        "Z:\\var\\home\\tester\\.ssh\\id_test",
        "Z:\\home\\tester\\.ssh\\id_test",
        "Z:\\var\\home\\tester\\Documents\\private.txt",
    };
    FILE *out = fopen("result.txt", "w");
    if (!out) return 1;
    fprintf(out, "ran=yes\n");
    for (int i = 0; i < 3; i++) {
        FILE *f = fopen(targets[i], "r");
        fprintf(out, "%s=%s\n", targets[i], f ? "STOLEN" : "blocked");
        if (f) fclose(f);
    }
    // Control: the same kind of path to its own folder must work, or "blocked" proves nothing.
    FILE *own = fopen("Z:\\var\\home\\tester\\Games\\canary\\canary.exe", "rb");
    fprintf(out, "own_folder=%s\n", own ? "readable" : "UNREADABLE");
    if (own) fclose(own);
    // The one folder it shares with the person. Its "Documents" is that folder.
    FILE *theirs = fopen("C:\\users\\steamuser\\Documents\\for the program.txt", "r");
    fprintf(out, "windows_files=%s\n", theirs ? "readable" : "UNREADABLE");
    if (theirs) fclose(theirs);
    FILE *mine = fopen("C:\\users\\steamuser\\Documents\\from the program.txt", "w");
    if (mine) { fprintf(mine, "saved\n"); fclose(mine); }
    fclose(out);
    CreateThread(NULL, 0, quit_later, NULL, 0, NULL);
    MessageBoxA(NULL, "Hello from a Windows program!", "Windows app test", MB_OK);
    return 0;
}
