mkdir -p /usr/libexec/myos /usr/share/myos/niri /etc/skel/.config/niri; cat >/usr/libexec/myos/window-settings <<'XX'
#!/usr/bin/bash
# Before the desktop starts: can niri read the files with the settings of the windows? With one mistake in one of them it uses
# none: other shortcuts, other looks. A new version can also forget a word that an old file still has. So only the file with
# the mistake is set aside, with ".mistake" behind its name. update-notice tells it after login. Nothing is deleted.
set -u
dir=${XDG_CONFIG_HOME:-$HOME/.config}/niri came=/etc/skel/.config/niri/config.kdl
list=${XDG_STATE_HOME:-$HOME/.local/state}/myos/set-aside
readable() { timeout 10 niri validate -c "$1" >/dev/null 2>&1; }
set_aside() { # file
    mv -f -- "$1" "$1.mistake" && mkdir -p "${list%/*}" && printf '%s\n' "$1.mistake" >>"$list"
}

mkdir -p "$dir"
[[ -s "$dir/config.kdl" ]] || cp "$came" "$dir/config.kdl"
! readable "$dir/config.kdl" || exit 0
# niri itself can also be what does not work. Then no file is at fault.
readable /usr/share/myos/niri/defaults.kdl || exit 0

# Each of the others alone, on top of what comes with the system.
try=$dir/.try.kdl
trap 'rm -f "$try"' EXIT
while read -r file; do
    file=$dir/$file
    [[ -e "$file" ]] || continue
    printf 'include "/usr/share/myos/niri/defaults.kdl"\ninclude "%s"\n' "$file" >|"$try"
    readable "$try" || set_aside "$file"
done < <(sed -n 's/^include optional=true "\([^"]*\)".*/\1/p' "$came")
# Still not? Then it is the file that lists the others.
readable "$dir/config.kdl" || { set_aside "$dir/config.kdl"; cp "$came" "$dir/config.kdl"; }
XX
cat >/usr/share/myos/niri/defaults.kdl <<'XX'
// OS defaults for niri. Do not edit: OS updates replace this file.
// Put your own settings in ~/.config/niri/user.kdl

input {
    // No keyboard layout here on purpose: niri then uses the one chosen in the installer.
    // Num Lock is on by a setting of the desktop (keyboardNumlock). On here would mean on for good: nothing can switch it off.
    touchpad {
        tap
        natural-scroll
    }
}

layout {
    gaps 8
    center-focused-column "never"
    default-column-width { proportion 0.5; }
    preset-column-widths {
        proportion 0.33333
        proportion 0.5
        proportion 0.66667
        proportion 1.0
    }
    // Off here would mean off everywhere. The colour of the window in front is in the rule below.
    shadow {
        on
        softness 34
        spread 3
        offset x=0 y=6
    }
}

// A soft glow around the window you are in.
window-rule {
    match is-active=true
    shadow {
        color "#7a5cff5c"
    }
}

// Window title bars stay on, so every app can be closed and moved with the mouse alone.

// The mouse in this corner shows all windows, also while it carries something. Not at the top left, where niri has it:
// people throw the mouse there to press the menu button.
gestures {
    hot-corners {
        bottom-left
    }
}

hotkey-overlay {
    skip-at-startup
    // Or it lists what has no shortcut, in English.
    hide-not-bound
}

screenshot-path "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png"

// The desktop shell shows its own message when a config change is wrong.
config-notification {
    disable-failed
}

// Needed for notifications from the shell to bring their app to the front.
debug {
    honor-xdg-activation-with-invalid-serial
}

layer-rule {
    match namespace="^quickshell$"
    place-within-backdrop true
}

window-rule {
    // The small window with a video on top of everything. Its title is in the language of Firefox.
    match app-id=r#"firefox$"# title="(?i)^(Picture-in-Picture|Vídeo em janela flutuante|Incrustation vidéo|Bild-im-Bild|Bild-i-bild|Obraz w obrazie|Görüntü içinde görüntü|Hình trong hình|Картинка в картинке|Зображення в зображенні|Εικόνα εντός εικόνας|ピクチャーインピクチャー|화면 속 화면|画中画|子母畫面|ภาพซ้อนภาพ|पिक्चर-इन-पिक्चर|ছবির মধ্যে ছবি|تصویر در تصویر|فديو معترِض|תמונה בתוך תמונה)$"
    match app-id=r#"^xdg-desktop-portal"#
    open-floating true
}

window-rule {
    match app-id=r#"^org\.myos\.welcome$"#
    open-floating true
    default-column-width { fixed 960; }
    default-window-height { fixed 640; }
}
// Asks for the password when the desktop itself does not run: see libexec/myos/desktop-failed.
window-rule {
    match app-id=r#"^org\.myos\.failed$"#
    open-floating true
    default-column-width { fixed 760; }
    default-window-height { fixed 260; }
}
// Shows how windows open, next to the page where one chooses it. The keyboard stays on that page.
window-rule {
    // Small, so people still see where they are writing.
    match app-id=r#"^org\.myos\.welcome$"# title="^[EÉ]mojis?$"
    default-column-width { fixed 500; }
    default-window-height { fixed 520; }
}
window-rule {
    match app-id=r#"^org\.myos\.welcome$"# title="^(Example window|Janela de exemplo|Ventana de ejemplo|Fenêtre d'exemple|Beispielfenster)$"
    default-column-width { fixed 440; }
    default-window-height { fixed 260; }
    default-floating-position x=24 y=24 relative-to="bottom-right"
    open-focused false
}

// Half a screen is too narrow for these on many laptops: Settings would show its list instead of the page one asked for.
window-rule {
    match app-id=r#"^dev\.duxlabs\.shell$"# title="^(Settings|Definições|Configurações|Ajustes|Paramètres|Einstellungen|System Monitor|Monitor [Dd]o [Ss]istema|Monitor del sistema|Moniteur système|Systemmonitor)$"
    default-column-width { fixed 1000; }
}

window-rule {
    match app-id="steam" title=r#"^notificationtoasts_\d+_desktop$"#
    default-floating-position x=10 y=10 relative-to="bottom-right"
    open-focused false
}

// Shortcuts follow Windows where Windows has one.
binds {
    // The lines with "//#" are the headings on the page with all shortcuts (Windows key + F1). It shows what has a title.
    //# Find and open
    // This is the Windows key tapped alone: myos-windows-key.service presses "Launch9" then. Also with "Mod", in case
    // it arrives before the Windows key is up. Not while a game runs, where a slip would throw people out of it.
    XF86Launch9 repeat=false hotkey-overlay-title="Find and open anything" { spawn "/usr/libexec/myos/shortcut" "menu"; }
    Mod+XF86Launch9 repeat=false { spawn "/usr/libexec/myos/shortcut" "menu"; }
    Mod+Space { spawn "dms" "ipc" "call" "spotlight" "toggle"; }
    // Only for people with two keyboards set, such as a Greek one and the American one. The bar shows which one is on.
    Mod+Shift+Space { switch-layout "next"; }
    Mod+E hotkey-overlay-title="Files" { spawn "thunar"; }
    Mod+I hotkey-overlay-title="Settings" { spawn "dms" "ipc" "call" "settings" "focusOrToggle"; }
    Mod+A hotkey-overlay-title="Wi-Fi, sound and Bluetooth" { spawn "dms" "ipc" "call" "control-center" "toggle"; }
    Mod+N hotkey-overlay-title="Notifications" { spawn "dms" "ipc" "call" "notifications" "toggle"; }
    Mod+V hotkey-overlay-title="Clipboard history" { spawn "dms" "ipc" "call" "clipboard" "toggle"; }
    // "." and ";" because each needs Shift on one of our keyboards, and Windows knows both.
    Mod+Period repeat=false hotkey-overlay-title="Emoji" { spawn "/usr/libexec/myos/welcome" "emoji"; }
    Mod+Semicolon repeat=false { spawn "/usr/libexec/myos/welcome" "emoji"; }
    XF86EmojiPicker repeat=false { spawn "/usr/libexec/myos/welcome" "emoji"; }
    Print hotkey-overlay-title="Screenshot" { screenshot; }
    Mod+Shift+S { screenshot; }
    Ctrl+Print { screenshot-screen; }
    Alt+Print { screenshot-window; }
    Mod+Return hotkey-overlay-title="Terminal" { spawn "foot"; }
    Mod+L hotkey-overlay-title="Lock the screen" { spawn "dms" "ipc" "call" "lock" "lock"; }
    Mod+X hotkey-overlay-title="Power menu" { spawn "dms" "ipc" "call" "powermenu" "toggle"; }

    //# Windows and desktops
    // niri has this one built in. The line is only for the page.
    //+ Alt+Tab hotkey-overlay-title="Switch between windows" {
    Mod+Tab repeat=false hotkey-overlay-title="See all windows" { toggle-overview; }
    Alt+F4 repeat=false hotkey-overlay-title="Close window" { close-window; }
    Mod+Q repeat=false { close-window; }
    Mod+D repeat=false hotkey-overlay-title="Show the desktop" { spawn "/usr/libexec/myos/shortcut" "desktop"; }
    Mod+F hotkey-overlay-title="Full width" { maximize-column; }
    F11 allow-inhibiting=true { fullscreen-window; }
    Mod+Shift+F { fullscreen-window; }
    Mod+R hotkey-overlay-title="Change width" { switch-preset-column-width; }
    Mod+Minus { set-column-width "-10%"; }
    Mod+Equal { set-column-width "+10%"; }
    Mod+Plus { set-column-width "+10%"; }
    Mod+T hotkey-overlay-title="Float or tile this window" { toggle-window-floating; }
    Mod+Left hotkey-overlay-title="Window to the left" { focus-column-left; }
    Mod+Right hotkey-overlay-title="Window to the right" { focus-column-right; }
    Mod+Shift+Left hotkey-overlay-title="Move window left" { move-column-left; }
    Mod+Shift+Right hotkey-overlay-title="Move window right" { move-column-right; }
    Mod+Up { focus-window-or-workspace-up; }
    Mod+Down hotkey-overlay-title="Next desktop" { focus-window-or-workspace-down; }
    Mod+Shift+Up { move-window-up-or-to-workspace-up; }
    Mod+Shift+Down hotkey-overlay-title="Move window to the next desktop" { move-window-down-or-to-workspace-down; }
    Mod+P repeat=false hotkey-overlay-title="Second screen" { spawn "/usr/libexec/myos/shortcut" "screens"; }
    Mod+Ctrl+Left { focus-monitor-left; }
    Mod+Ctrl+Right { focus-monitor-right; }
    Mod+Ctrl+Shift+Left { move-column-to-monitor-left; }
    Mod+Ctrl+Shift+Right { move-column-to-monitor-right; }

    //# Help
    // The way out of a program that hangs. So a game that takes the whole keyboard cannot block these two.
    Ctrl+Shift+Escape allow-inhibiting=false hotkey-overlay-title="Task manager" { spawn "dms" "ipc" "call" "processlist" "focusOrToggle"; }
    Ctrl+Alt+Delete repeat=false allow-inhibiting=false hotkey-overlay-title="Fix a problem" { spawn "/usr/libexec/myos/welcome" "repair" "hangs"; }
    Mod+U repeat=false hotkey-overlay-title="Easier to see and use" { spawn "/usr/libexec/myos/welcome" "easier"; }
    Mod+Ctrl+O repeat=false hotkey-overlay-title="Keyboard on the screen" { spawn "/usr/libexec/myos/easier" "toggle" "keyboard"; }
    Mod+Ctrl+Return repeat=false allow-when-locked=true hotkey-overlay-title="Read the screen aloud" { spawn "/usr/libexec/myos/easier" "toggle" "reader"; }
    // Signs such as / and = need Shift on many keyboards (Portuguese, German) and then never match.
    // So anything important sits on a letter, an arrow or an F key.
    Mod+F1 repeat=false hotkey-overlay-title="Show all shortcuts" { spawn "/usr/libexec/myos/welcome" "shortcuts"; }
    Mod+Slash repeat=false { spawn "/usr/libexec/myos/welcome" "shortcuts"; }

    // Mouse wheel while holding Super
    Mod+WheelScrollDown cooldown-ms=150 { focus-column-right; }
    Mod+WheelScrollUp cooldown-ms=150 { focus-column-left; }
    Mod+Shift+WheelScrollDown cooldown-ms=150 { focus-workspace-down; }
    Mod+Shift+WheelScrollUp cooldown-ms=150 { focus-workspace-up; }

    Mod+1 { focus-workspace 1; }
    Mod+2 { focus-workspace 2; }
    Mod+3 { focus-workspace 3; }
    Mod+4 { focus-workspace 4; }
    Mod+Shift+1 { move-column-to-workspace 1; }
    Mod+Shift+2 { move-column-to-workspace 2; }
    Mod+Shift+3 { move-column-to-workspace 3; }
    Mod+Shift+4 { move-column-to-workspace 4; }

    // Media keys
    XF86AudioRaiseVolume allow-when-locked=true { spawn "dms" "ipc" "call" "audio" "increment" "5"; }
    XF86AudioLowerVolume allow-when-locked=true { spawn "dms" "ipc" "call" "audio" "decrement" "5"; }
    XF86AudioMute allow-when-locked=true { spawn "dms" "ipc" "call" "audio" "mute"; }
    XF86AudioMicMute allow-when-locked=true { spawn "dms" "ipc" "call" "audio" "micmute"; }
    XF86AudioPlay allow-when-locked=true { spawn "dms" "ipc" "call" "mpris" "playPause"; }
    XF86AudioNext allow-when-locked=true { spawn "dms" "ipc" "call" "mpris" "next"; }
    XF86AudioPrev allow-when-locked=true { spawn "dms" "ipc" "call" "mpris" "previous"; }
    XF86AudioStop allow-when-locked=true { spawn "dms" "ipc" "call" "mpris" "stop"; }
    XF86MonBrightnessUp allow-when-locked=true { spawn "dms" "ipc" "call" "brightness" "increment" "5" ""; }
    XF86MonBrightnessDown allow-when-locked=true { spawn "dms" "ipc" "call" "brightness" "decrement" "5" ""; }

    // Special keys that some keyboards and laptops have. Keys for Wi-Fi and sleep work without us.
    XF86Search repeat=false { spawn "/usr/libexec/myos/shortcut" "menu"; }
    XF86Explorer repeat=false { spawn "thunar"; }
    XF86MyComputer repeat=false { spawn "thunar"; }
    XF86HomePage repeat=false { spawn "/usr/libexec/myos/shortcut" "web"; }
    XF86WWW repeat=false { spawn "/usr/libexec/myos/shortcut" "web"; }
    XF86Mail repeat=false { spawn "/usr/libexec/myos/shortcut" "mail"; }
    XF86Calculator repeat=false { spawn "/usr/libexec/myos/shortcut" "sums"; }
    XF86Display repeat=false { spawn "/usr/libexec/myos/shortcut" "screens"; }
    XF86ScreenSaver repeat=false { spawn "dms" "ipc" "call" "lock" "lock"; }
    XF86TouchpadToggle repeat=false { spawn "/usr/libexec/myos/shortcut" "touchpad"; }
    XF86KbdBrightnessUp { spawn "/usr/libexec/myos/shortcut" "keyboard-light" "up"; }
    XF86KbdBrightnessDown { spawn "/usr/libexec/myos/shortcut" "keyboard-light" "down"; }
    XF86KbdLightOnOff repeat=false { spawn "/usr/libexec/myos/shortcut" "keyboard-light" "toggle"; }

    // Lets you escape from an app that has grabbed the keyboard
    Mod+Escape allow-inhibiting=false { toggle-keyboard-shortcuts-inhibit; }
}
XX
cat >/etc/skel/.config/niri/config.kdl <<'XX'
// This file only lists other files. Later ones win.
// Want to change something? Use the Settings app (Super+I), or create user.kdl next to this file.

// 1. Defaults that come with the OS. Updated safely with every OS update.
include "/usr/share/myos/niri/defaults.kdl"
// The list of shortcuts in your language.
include optional=true "myos-words.kdl"

// 2. Written by the Settings app.
include optional=true "dms/colors.kdl"
include optional=true "dms/layout.kdl"
include optional=true "dms/alttab.kdl"
include optional=true "dms/animations.kdl"
include optional=true "dms/binds.kdl"
include optional=true "dms/outputs.kdl"
include optional=true "dms/cursor.kdl"
include optional=true "dms/input.kdl"
// There while the key for the touchpad has switched it off.
include optional=true "myos-touchpad.kdl"
include optional=true "dms/windowrules.kdl"
include optional=true "dms/wpblur.kdl"

// 3. Tiling or floating windows. Written by: myos windows floating
include optional=true "myos-windows.kdl"
// The folder for pictures of the screen, by its name in your language.
include optional=true "myos-folders.kdl"

// How windows look and open. Written by: Windows and animations
include optional=true "myos-look.kdl"

// 4. Yours. The OS never touches this file.
include optional=true "user.kdl"
XX
export HOME=/tmp/h; run() { bash /usr/libexec/myos/window-settings; echo "$1 => $? | $(cd $HOME/.config/niri; ls -A . dms | tr '\n' ' ') | $(sed 's|.*/niri/||' $HOME/.local/state/myos/set-aside 2>/dev/null | tr '\n' ' ')$(niri validate -c $HOME/.config/niri/config.kdl >/dev/null 2>&1 && echo VALID || echo BAD)"; rm -f $HOME/.local/state/myos/set-aside; }
new() { rm -rf $HOME; mkdir -p $HOME/.config/niri/dms; cp /etc/skel/.config/niri/config.kdl $HOME/.config/niri/; echo 'layout { gaps 33; }' >$HOME/.config/niri/user.kdl; echo 'input { keyboard { numlock; }; }' | sed 's/; }; }/\n}\n}/' >$HOME/.config/niri/dms/input.kdl; }
cd /tmp; new; time run "all right"
new; echo 'layout { gapz 3; }' >>$HOME/.config/niri/user.kdl; time run "unknown word in user.kdl"
new; echo 'binds { Mod+T { ' >$HOME/.config/niri/dms/binds.kdl; run "half a file binds.kdl"
new; echo 'nonsense {' >>$HOME/.config/niri/config.kdl; run "config.kdl itself"
new; : >$HOME/.config/niri/config.kdl; run "empty config.kdl"
rm -rf $HOME; run "nothing there"
new; echo 'layout { gapz 3; }' >>$HOME/.config/niri/user.kdl; echo 'x {' >$HOME/.config/niri/dms/outputs.kdl; run "two mistakes"
