#!/usr/bin/python3
# Small changes to the desktop's own files, made while the image is built. The desktop is good, but it is made for people who
# set up their system themselves. Some of its pages would break ours, or talk about things that are not here.
# If a change does not fit a newer version, that one is left out and the build says so: an old page is better than no update.
# desktop-changes.py FOLDER FOLDER_WITH_OUR_PAGES
import json
import pathlib
import re
import sys

shell, ours = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
problems = 0


def warn(what):
    global problems
    problems += 1
    print(f"::warning::This change to the desktop no longer fits, see build/desktop-changes.py: {what}")


def change(why, file, old, new):
    path = shell / file
    text = path.read_text(encoding="utf-8") if path.is_file() else ""
    if text.count(old) != 1:
        return warn(why)
    path.write_text(text.replace(old, new), encoding="utf-8")


# The app menu writes "Plugin" next to some lines, which says nothing to people. Labels that say something stay.
change("the word Plugin", "Modals/DLauncherV2/Components/LauncherRow.qml",
       'root.item.type !== "dmenu" && !Live',
       'root.item.type !== "dmenu" && (root.item.type !== "plugin" || (root.item.badgeLabel ?? "") !== "") && !Live')

# Pages of Settings that are not for this system. The number is the one in the list for searching.
HIDDEN = {
    "compositor_includes": 74,  # its buttons take our own settings out
    "greeter": 31, "greeter_auth": 62,  # would set up our login screen a second time, in another way
    "sounds": 15,  # needs a part that is not here
    "network_firewall": 92,  # a red warning about a program that is not here. Why there is none: skill os-security
    "multiplexers": 32,  # for a kind of terminal program that is not here
    "updater_changelog": 66,  # the news about the desktop alone. Ours are in the window "Updates"
}
change("hidden pages of Settings", "Common/SettingsTabs.qml",
       "    function isVisible(entry) {\n        if (!entry)\n",
       f"    function isVisible(entry) {{\n        if (!entry || {json.dumps(list(HIDDEN))}.includes(entry.id))\n")
index = shell / "translations/settings_search_index.json"
lines = json.loads(index.read_text(encoding="utf-8")) if index.is_file() else []
kept = [line for line in lines if line.get("tabIndex") not in HIDDEN.values() and (line.get("tabIndex") != 20 or line.get("label") == "Software updates")]
if len(lines) - len(kept) < 40 or not any(line.get("tabIndex") == 20 for line in kept):
    warn("hidden pages in the search of Settings")
else:
    index.write_text(json.dumps(kept, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

# One place for updates: ours.
page = shell / "Modules/Settings/SoftwareUpdatesTab.qml"
if page.is_file():
    page.write_text((ours / "settings-updates.qml").read_text(encoding="utf-8"), encoding="utf-8")
else:
    warn("the page for updates")

# The keyboard. There, people had to know that theirs is called "pt", and picking a shortcut for changing between two of them
# turned every keyboard into an American one: the desktop then wrote a setting for niri that names no keyboard at all.
page = shell / "Modules/Settings/KeyboardTab.qml"
text = page.read_text(encoding="utf-8") if page.is_file() else ""
new, found = re.subn(r'            SettingsCard \{\n(?:(?!\n            \}\n).)*?settingKey: "keyboardLayoutsSettings".*?\n            \}\n',
                     lambda _: (ours / "settings-keyboard.qml").read_text(encoding="utf-8"), text, count=1, flags=re.S)
if found and new.count("SettingsCard {") == text.count("SettingsCard {") and "keyboardOptions" not in new and "import QtQuick\n" in new:
    page.write_text(new.replace("import QtQuick\n", "import QtQuick\nimport Quickshell\n", 1), encoding="utf-8")
    lines = [line for line in json.loads(index.read_text(encoding="utf-8")) if line.get("section") != "keyboardOptions"]
    for line in lines:
        if line.get("section") == "keyboardLayoutsSettings":
            line.pop("description", None)
    index.write_text(json.dumps(lines, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
else:
    warn("the keyboard in Settings")

# The bar shows which keyboard is on, for people who have two of them. Everyone else does not see it.
change("the keyboard in the bar", "Modules/SurfaceWidgets/SurfaceWidgetFactory.qml",
       '            "sysmon": DgopService.dgopAvailable\n',
       '            "sysmon": DgopService.dgopAvailable,\n            "keyboard_layout_name": KeyboardLayoutService.layoutCount > 1\n')
# The same list a second time. This one decides what is drawn, the other one what the mouse can open.
change("the keyboard in the bar, drawn", "Modules/SurfaceWidgets/SurfaceWidgetHost.qml",
       '            "sysmon": dgopAvailable,\n', '            "sysmon": dgopAvailable,\n            "keyboard_layout_name": KeyboardLayoutService.layoutCount > 1,\n')

# Our helpers that say "no app here opens this yet" are not an app that someone chose.
change("default apps", "Modules/Settings/DefaultAppsTab.qml",
       "            if (!desktopFileId) {", '            if (!desktopFileId || desktopFileId.startsWith("myos-no-")) {')

# Files in the app menu (see usr/bin/dsearch). Opened the way the file manager does it: the menu's own way puts the file behind
# the whole command, and then a sealed app starts without being allowed to see it. "Open with" has only that way, so it is mended.
change("opening a file from the menu", "Services/SessionService.qml", """        const fallback = () => Qt.openUrlExternally("file://" + path);
        if (!DMSService.isConnected) {
            fallback();
            return;
        }
        DMSService.sendRequest("mime.getDefault", {
            "path": path
        }, response => {
            const entry = resolveDesktopId(response?.result?.desktopId);
            if (!entry) {
                fallback();
                return;
            }
            launchDesktopEntry(entry, false, [path]);
        });
""", """        const prefix = (Quickshell.env("DMS_DEFAULT_LAUNCH_PREFIX") || "").split(" ").filter(word => word);
        spawnApp(prefix.concat(["gio", "open", path]), Quickshell.env("HOME"), restoreWrapperEnv({}));
""")
change("Open with, for sealed apps", "Services/SessionService.qml",
       "        let cmd = args?.length ? [...desktopEntry.command, ...args] : desktopEntry.command;\n",
       """        let cmd = [...desktopEntry.command];
        // Flatpak hands over the files between "@@" and "@@", or the addresses between "@@u" and "@@".
        const end = cmd.lastIndexOf("@@"), uris = cmd[end - 1] === "@@u";
        const files = (args || []).map(one => uris && one.startsWith("/") ? "file://" + one.split("/").map(encodeURIComponent).join("/") : one);
        cmd.splice(end > 0 && (uris || cmd[end - 1] === "@@") ? end : cmd.length, 0, ...files);
""")
# Under the apps, a few files are enough. The page for files shows more of them.
change("fewer files under the apps", "Modals/DLauncherV2/Controller.qml", "                limit: 20,\n                fuzzy: true,\n",
       '                limit: currentMode === "all" ? (queryType === "dir" ? 3 : 6) : 20,\n                fuzzy: true,\n')
# Files come a moment later than the rest. If by then only "Look in the app store" is there to pick, the file is the better first one.
change("a found file is the first choice", "Modals/DLauncherV2/Controller.qml",
       'var restoreSelection = preserveSelectionAfterUpdate(searchMode === "files");\n        var fileSections = [];',
       'var restoreSelection = preserveSelectionAfterUpdate(searchMode === "files" || (fileItems.length > 0 && /^myos-(app|web)$/.test(selectedItem?.id || "")));\n        var fileSections = [];')

# The menu in the corner names the first kind of apps in the alphabet as its title. That is "All" only in English: in Portuguese it said
# "Settings" above every app. The small pictures next to the kinds were missing too.
change("the title of the app menu", "Services/AppSearchService.qml", "        _cachedCategories = Array.from(categories).sort();\n",
       '        const all = I18n.tr("All");\n        categories.delete(all);\n'
       "        _cachedCategories = [all].concat(Array.from(categories).sort((a, b) => a.localeCompare(b)));\n")
change("the pictures of the kinds of apps", "Services/AppSearchService.qml", '        return categoryIcons[category] || "folder";\n',
       '        const kind = Object.keys(categoryIcons).find(name => name === category || I18n.tr(name) === category);\n'
       '        return categoryIcons[kind] || "folder";\n')

# The login screen never let the screen go dark. The time can be made shorter for a test.
change("the login screen going dark", "login-screen/shell.qml", "    GreeterSurface {}\n", """    GreeterSurface {}

    IdleMonitor {
        timeout: Number(Quickshell.env("MYOS_LOGIN_OFF") || 600)
        onIsIdleChanged: {
            Quickshell.execDetached(["niri", "msg", "action", isIdle ? "power-off-monitors" : "power-on-monitors"]);
            isIdle ? GreeterState.dark = true : lightAgain.start();
            if (!isIdle)
                GreeterState.woken();
        }
    }
    Timer { id: lightAgain; interval: 500; onTriggered: GreeterState.dark = false }
""")
change("what the login screen needs for that", "login-screen/shell.qml", "import Quickshell\n", "import Quickshell\nimport Quickshell.Wayland\n")
# People wake a dark screen with any key. That key went into the password, and "back" (Esc) left the place to type it. Now it only wakes
# the screen, here and on the lock screen. The key comes a moment after "somebody is there", hence the half second.
change("whether the login screen is dark", "login-screen/Modules/Greetd/GreeterState.qml",
       '    property string passwordBuffer: ""\n', '    property bool dark: false\n    signal woken\n    property string passwordBuffer: ""\n')
# After that, the picture comes out of the black. A virtual screen shows nothing at all until something in the picture changes, so
# without this it stayed black until the clock went on. The black part is only there while it fades, so it cannot get stuck.
WAKE = """
        Rectangle {
            id: wake
            anchors.fill: parent
            color: "black"
            opacity: 0
            visible: opacity > 0
            NumberAnimation { id: wakeFade; target: wake; property: "opacity"; from: 1; to: 0; duration: 600 }
            Connections {
                target: %s
                function %s
            }
        }
"""
change("the login screen's picture after the dark", "login-screen/Modules/Greetd/GreeterSurface.qml",
       "            screen: root.modelData\n        }\n", "            screen: root.modelData\n        }\n" + WAKE % ("GreeterState", "onWoken() { wakeFade.restart(); }"))
change("the lock screen's picture after the dark", "Modules/Lock/LockSurface.qml", "    Component.onCompleted: forceActiveFocus()\n",
       WAKE.lstrip("\n") % ("IdleService", "onMonitorsOffChanged() { if (!IdleService.monitorsOff) wakeFade.restart(); }") + "\n    Component.onCompleted: forceActiveFocus()\n")
change("what the lock screen needs for that", "Modules/Lock/LockSurface.qml", "import qs.Modules.ScreenCorners\n", "import qs.Modules.ScreenCorners\nimport qs.Services\n")
change("the key that wakes the login screen", "login-screen/Modules/Greetd/GreeterAuthWidget.qml",
       "                        Keys.onPressed: event => {\n                            event.accepted = false;\n",
       "                        Keys.onPressed: event => {\n                            event.accepted = GreeterState.dark;\n"
       "                            if (GreeterState.dark) {\n                                GreeterState.dark = false;\n"
       "                                return;\n                            }\n")
change("whether the lock screen is dark", "Services/IdleService.qml", "    onMonitorsOffChanged: {\n", """    property bool dark: false
    Timer { id: lightAgain; interval: 500; onTriggered: root.dark = false }
    Connections {
        target: SessionService
        function onSessionResumed() { root.dark = false; }
    }

    onMonitorsOffChanged: {
        monitorsOff ? dark = true : lightAgain.start();
""")
change("the key that wakes the lock screen", "Modules/Lock/Widgets/LockAuthWidget.qml",
       "                        if (root.demoMode)\n                            return;\n\n                        root.pam.retryFprintOnActivity();\n",
       "                        if (root.demoMode)\n                            return;\n\n                        root.pam.retryFprintOnActivity();\n"
       "                        if (IdleService.dark) {\n                            IdleService.dark = false;\n"
       "                            event.accepted = true;\n                            return;\n                        }\n")
# The health of a drive in the task manager. It names a program for people who test drives by hand. Our own warnings do not need it.
change("the missing program for drives", "Modules/ProcessList/DriveCard.qml",
       'visible: DriveService.smartctlPath === "" && DriveService.installCommand === ""', "visible: false")
change("the button for that program", "Modules/ProcessList/DriveCard.qml",
       'visible: DriveService.smartctlPath === "" && DriveService.installCommand !== ""', "visible: false")

# Laptops with two graphics chips: a line in the menu of an app starts it on the NVIDIA one. Only where that makes a difference.
change("the fast graphics card", "Services/SessionService.qml", "nvidia=; command -v prime-run >/dev/null 2>&1 && nvidia=prime-run\n",
       "nvidia=; [ -x /usr/libexec/myos/second-nvidia ] && /usr/libexec/myos/second-nvidia && nvidia=prime-run\n")
for file in ("Modules/Dock/DockContextMenu.qml", "Modals/DLauncherV2/ActionPanel.qml", "Modals/DLauncherV2/LauncherContextMenu.qml"):
    change("its name", file, 'I18n.tr("Launch on dGPU")', 'I18n.trFor("myosLook", "Start on the fast graphics card")')

# The lock screen page: two cards that can only say "not available, install fprintd" on a PC without the parts for them.
change("videos on the lock screen", "Modules/Settings/LockScreenTab.qml", """        SettingsDeferred {
            SettingsCard {
                width: parent.width
                iconName: "movie"
""", """        SettingsDeferred {
            when: MultimediaService.available
            SettingsCard {
                width: parent.width
                iconName: "movie"
""")
change("fingerprint and security key", "Modules/Settings/LockScreenTab.qml", """        SettingsDeferred {
            SettingsCard {
                width: parent.width
                iconName: "key"
""", """        SettingsDeferred {
            when: root.lockFprintToggleAvailable || root.lockU2fToggleAvailable
            SettingsCard {
                width: parent.width
                iconName: "key"
""")
gone = {"videoScreensaver", "lockScreenVideoEnabled", "lockScreenVideoCycling", "lockAuthSource", "lockPamPath", "enableFprint", "enableU2f", "lockU2fPamPath",
        "u2fMode", "lockScreenSecurityKeyShortcutEnabled", "lockPamExternallyManaged"}
lines = json.loads(index.read_text(encoding="utf-8")) if index.is_file() else []
if len(gone & {line.get("section") for line in lines}) == len(gone):
    index.write_text(json.dumps([line for line in lines if line.get("section") not in gone], ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
else:
    warn("the search in Settings, for the lock screen")

# The words people know from Windows find nothing in the app menu, only the desktop's own names for things do.
# In all our languages at once: many people type the English word anyway.
WORDS = {
    "dms_settings": "control panel;preferences;options;configuration;painel de controlo;definições;preferências;opções;configurações;"
                    "panel de control;configuración;preferencias;opciones;panneau de configuration;préférences;réglages;options;"
                    "systemsteuerung;einstellungen;optionen;konfiguration;settings",
    "dms_sysmon": "task manager;processes;performance;cpu;ram;memory;gestor de tarefas;processos;desempenho;memória;"
                  "administrador de tareas;procesos;rendimiento;memoria;gestionnaire des tâches;processus;performances;mémoire;"
                  "task-manager;taskmanager;prozesse;leistung;arbeitsspeicher",
    "dms_notepad": "notes;text;sticky;bloco de notas;notas;texto;bloc de notas;bloc-notes;texte;editor;notizen;notizblock",
    "dms_colorpicker": "eyedropper;colour;color;pipette;conta-gotas;cor;cuentagotas;color;pipette;couleur;farbe",
}
for name, words in WORDS.items():
    change(f"words that find {name}", "Services/AppSearchService.qml", f'                id: "{name}",\n',
           f'                id: "{name}",\n                keywords: {json.dumps(sorted(set(words.split(";"))), ensure_ascii=False)},\n')
# The same for the apps that come along. Their own words are English, and "uninstall" finds no store.
APPS = {
    "io.github.kolunmi.bazaar": "install;uninstall;remove;add or remove programs;programs and features;microsoft store;play store;download apps;loja;instalar;"
                                "desinstalar;remover;programas;tienda;instalar;desinstalar;eliminar;boutique;magasin;installer;désinstaller;supprimer;"
                                "installieren;deinstallieren;entfernen;programme",
    "org.mozilla.firefox": "pdf;navegador;navigateur;explorador;site;página",
    "org.gnome.loupe": "photos;pictures;images;fotos;fotografias;imagens;fotografías;imágenes;bilder",
    "org.gnome.showtime": "films;movies;mp4;mkv;filme;filmes;película;películas;vidéo;vidéos;videos",
    "org.gnome.decibels": "music;song;mp3;música;canção;canción;musique;chanson;musik;lied",
    "org.gnome.texteditor": "notepad;txt;bloco de notas;bloc de notas;bloc-notes;notizen",
    "foot": "linha de comandos;consola;línea de comandos;consola;ligne de commande;console;invite de commandes;kommandozeile;eingabeaufforderung;konsole",
    "thunar": "explorador de ficheiros;ficheiros;pastas;documentos;o meu computador;lixo;reciclagem;explorador de archivos;archivos;carpetas;mi pc;"
              "este equipo;papelera;explorateur de fichiers;fichiers;dossiers;poste de travail;corbeille;dateien;ordner;dateimanager;dieser pc;papierkorb",
    "org.gnome.fileroller": "descompactar;extrair;comprimir;descomprimir;extraer;décompresser;extraire;archive;entpacken;packen;archiv",
    "org.gnome.calculator": "calc;sums;contas;cuentas;calculette;taschenrechner;rechner",
}
extra = {name: list(dict.fromkeys(words.split(";"))) for name, words in APPS.items()}
change("words that find the apps that come along", "Services/AppSearchService.qml",
       "                        keywords: app.keywords ? app.keywords.map(k => k.toLowerCase()) : []\n",
       "                        keywords: (app.keywords ? app.keywords.map(k => k.toLowerCase()) : []).concat(root.moreWords[(app.id || \"\").toLowerCase().replace(/\\.desktop$/, \"\")] || [])\n")
change("those words", "Services/AppSearchService.qml", "    function _visibleSearchIndex() {\n",
       f"    readonly property var moreWords: ({json.dumps(extra, ensure_ascii=False)})\n\n    function _visibleSearchIndex() {{\n")
change("words that find the desktop's own windows", "Services/AppSearchService.qml", "                comment: plugin.comment,\n                action: plugin.action,\n",
       "                comment: plugin.comment,\n                keywords: plugin.keywords || [],\n                action: plugin.action,\n")
change("searching for those words", "Services/AppSearchService.qml", "|| app.comment.toLowerCase().includes(lowerQuery));",
       "|| (lowerQuery.trim().length > 1 && app.keywords.some(word => word.startsWith(lowerQuery.trim()))));")
change("counting those words", "Modals/DLauncherV2/ItemTransformers.js", """        subtitle: app.comment || "",
        icon: iconName,
        iconType: iconType,
        section: "apps",
        data: app,
        isCore: true,
""", """        subtitle: "",
        keywords: app.keywords || [],
        icon: iconName,
        iconType: iconType,
        section: "apps",
        data: app,
        isCore: true,
""")
POWER = {
    'lock: ["lock"]': 'lock: ["lock", "bloquear", "verrouiller", "sperren"]',
    'logout: ["logout", "exit", "sign out"]': 'logout: ["logout", "log out", "log off", "exit", "sign out", "terminar sessão", "sair", "cerrar sesión", "salir", "se déconnecter", "déconnexion", "abmelden"]',
    'suspend: ["suspend", "sleep"]': 'suspend: ["suspend", "sleep", "standby", "suspender", "dormir", "mettre en veille", "veille", "energie sparen", "bereitschaft", "schlafen"]',
    'reboot: ["reboot", "restart"]': 'reboot: ["reboot", "restart", "reiniciar", "redémarrer", "neu starten", "neustart"]',
    'poweroff: ["poweroff", "shutdown", "halt"]': 'poweroff: ["poweroff", "power off", "shutdown", "shut down", "turn off", "switch off", "halt", "desligar", "encerrar", "éteindre", "arrêter", "herunterfahren", "ausschalten"]',
}
for old, new in POWER.items():
    change(f"words for {old[:8]}", "Services/AppSearchService.qml", old, new)
# Someone who types the whole word means that, and not an app that has the word somewhere in its description.
change("a whole word about power comes first", "Services/AppSearchService.qml", """                        keywords: a.keywords,
                        isBuiltInLauncher: true,
                        builtInPluginId: pluginId
                    }));
        }

        if (pluginId === "dms_clipboard_search") {""", """                        keywords: a.keywords,
                        wholeWord: a.name.toLowerCase() === q || a.keywords.includes(q),
                        isBuiltInLauncher: true,
                        builtInPluginId: pluginId
                    }));
        }

        if (pluginId === "dms_clipboard_search") {""")
change("and among the apps, where the first place is", "Modals/DLauncherV2/Controller.qml", """                item._preScored = 900 - j;
""", """                item._preScored = blItems[j].wholeWord ? 9000 : 900 - j;
                if (blItems[j].wholeWord)
                    item.section = "apps";
""")
# From the app menu these happened at once: a few letters and Enter, and everything that was open is gone. Now it opens the
# power menu with that button chosen, and there it has to be held, as everywhere else. Two lines were only for experts.
change("asking before the PC goes off", "Services/AppSearchService.qml", """            return true;
        }
        return SessionService.executePowerAction(action);
""", """            return true;
        }
        if (action !== "suspend" && SettingsData.powerActionConfirm && SettingsData.powerMenuActions.includes(action)) {
            SessionService.chosenPowerAction = action;
            Qt.callLater(() => PopoutService.openPowerMenu());
            return true;
        }
        return SessionService.executePowerAction(action);
""")
change("lines about power that only experts know", "Services/AppSearchService.qml",
       'const ids = ["lock", "logout", "suspend", "hibernate", "reboot", "softreboot", "poweroff", "restart"];',
       'const ids = ["lock", "logout", "suspend", "hibernate", "reboot", "poweroff"];')
change("the button that was chosen", "Services/SessionService.qml", "    function getPowerActionData(action) {\n",
       '    property string chosenPowerAction: ""\n\n    function getPowerActionData(action) {\n')
change("the power menu starts at that button", "Modules/PowerMenu/PowerMenuContent.qml", """        const defaultAction = SettingsData.powerMenuDefaultAction || "logout";
""", """        const defaultAction = SessionService.chosenPowerAction || SettingsData.powerMenuDefaultAction || "logout";
""")
change("and only this once", "Modals/PowerMenuModal.qml", """    onDialogClosed: () => {
        contentLoader.item?.cancelHold();
""", """    onDialogClosed: () => {
        contentLoader.item?.cancelHold();
        SessionService.chosenPowerAction = "";
""")

# "About this PC" in the app menu opens the last page of the system monitor. There, the things people look for come first,
# and the desktop's own numbers last. "3 errors, 9 warnings" was about parts that are left out here on purpose.
change("opening a page of the system monitor", "DMSShellIPC.qml", """            return "PROCESSLIST_OPEN_SUCCESS";
        }
""", """            return "PROCESSLIST_OPEN_SUCCESS";
        }

        function openWith(page: string): string {
            PopoutService.showProcessListModal(page);
            return "PROCESSLIST_OPEN_SUCCESS";
        }

        function drive(): string {
            return DgopService.drivePlace(SettingsData.controlCenterWidgets.find(tile => tile.id === "diskUsage")?.mountPath || "/");
        }
""")
change("the page about this PC", "Modals/ProcessListModal.qml", """        if (t === "disk") {
            currentTab = 2;
""", """        if (t === "system") {
            currentTab = 3;
        } else if (t === "disk") {
            currentTab = 2;
""")
page = "Modules/ProcessList/SystemView.qml"
monitor = (shell / page).read_text(encoding="utf-8") if (shell / page).is_file() else ""
rows = re.search(r"    readonly property var aboutRows: \[(.*)\]\n", monitor)
rows = re.split(r", (?=row\()", rows[1]) if rows else []
if len(rows) == 10 and '"DMS"' in rows[0] and "Distribution" in rows[3] and "displays" in rows[9]:
    change("the first lines about this PC", page, f"aboutRows: [{', '.join(rows)}]", f"aboutRows: [{', '.join(rows[i] for i in (5, 6, 7, 8, 9, 3, 4, 0))}]")
    change("the first lines about this PC, left", page, "root.aboutRows.slice(0, 5)", "root.aboutRows.slice(0, 4)")
    change("the first lines about this PC, right", page, "root.aboutRows.slice(5)", "root.aboutRows.slice(4)")
else:
    warn("the first lines about this PC")
change("the order of the parts, left", page, "[0, 3, 4, 6] : [0, 1, 2, 3, 4, 5, 6]", "[1, 3, 4, 6] : [1, 2, 4, 5, 6, 3, 0]")
change("the order of the parts, right", page, "? [1, 2, 5] : []", "? [2, 5, 0] : []")
change("a check that is not about this system", page,
       ', row(I18n.tr("System check"), doctorText, doctorIssues.map(r => r.name + ": " + r.message).join("\\n"), false, facts.doctorRunning)]', "]")
change("the desktop's own welcome and check", "Modules/Settings/AboutTab.qml", """                SettingsNavRow {
                    iconName: "waving_hand"
                    title: I18n.tr("Show welcome")
                    onClicked: FirstLaunchService.showWelcome()
                }

                SettingsNavRow {
                    iconName: "vital_signs"
                    title: I18n.tr("System check")
                    onClicked: FirstLaunchService.showDoctor()
                }
""", "")

# Our own settings are what the desktop starts from. In the file of a person is only what they changed themselves. So a better
# setting in an update reaches everyone who did not choose something else, and a damaged file still gives our desktop.
settings = json.loads((ours / "our-settings.json").read_text(encoding="utf-8"))
known = "".join((shell / place / "Common/settings" / name).read_text(encoding="utf-8")
                for place, name in ((".", "SettingsSpec.js"), ("DCommon", "SharedSettingsSpec.js")))
for key in settings:
    if f"\n    {key}: {{" not in known:
        warn(f"our setting {key}")
change("our own settings", "Common/settings/SettingsSpec.js", "var SPEC = Util.mergeSpec(Shared.SPEC, LOCAL_SPEC);\n",
       "var SPEC = Util.mergeSpec(Shared.SPEC, LOCAL_SPEC);\n\nconst OURS = " + json.dumps(settings, ensure_ascii=False) + """;
for (const key in OURS) {
    if (!SPEC[key])
        continue;
    const def = key === "dockConfigs" ? OURS[key].map(dock => Object.assign(DockConfig.create(dock.id, dock.name), dock)) : OURS[key];
    SPEC[key] = Object.assign({}, SPEC[key], { def: def });
}
""")

# "Disk usage" in the menu with Wi-Fi and sound. The first place is the locked part of our system: 14 MB and always full. The
# desktop knows every drive only once, under the first place where it is opened, and that is not the same on every PC.
change("the drive with everything on it", "Services/DgopService.qml", "    function initializeDiskMounts() {\n", """    function drivePlace(place: string): string {
        const ours = ["/var/home", "/var", "/sysroot", "/etc"];
        if (place !== "/" && !ours.includes(place))
            return place;
        return ours.find(name => (diskMounts || []).some(mount => mount.mount === name)) ?? place;
    }

    function initializeDiskMounts() {
""")
change("the tile with that drive", "Modules/ControlCenter/Widgets/DiskUsageTile.qml", 'widgetData.mountPath || "/"', 'DgopService.drivePlace(widgetData.mountPath || "/")')
change("its list with that drive", "Modules/ControlCenter/Components/CcDetailBand.qml", 'currentMountPath: widgetEntry?.mountPath || "/"', 'currentMountPath: DgopService.drivePlace(widgetEntry?.mountPath || "/")')

# Settings: the time zone and the password are where people look for them. Both open our own window at the right place.
change("processes for the date page", "Modules/Settings/DateTimeTab.qml", "import QtQuick\n", "import QtQuick\nimport Quickshell\n")
change("the time zone on the date page", "Modules/Settings/DateTimeTab.qml", """                settingKey: "timeFormat"
                iconName: "schedule"
""", """                settingKey: "timeFormat"
                iconName: "schedule"

                SettingsNavRow {
                    title: I18n.trFor("myosLook", "Time zone")
                    onClicked: Quickshell.execDetached(["/usr/libexec/myos/welcome", "account", "zone"])
                }
""")
change("processes for the account page", "Modules/Settings/UserAccountsTab.qml", "import QtQuick\n", "import QtQuick\nimport Quickshell\n")
change("the password on the account page", "Modules/Settings/UserAccountsTab.qml", """            settingKey: "userProfile"
""", """            settingKey: "userProfile"

            SettingsNavRow {
                iconName: "password"
                title: I18n.trFor("myosLook", "Change your password")
                onClicked: Quickshell.execDetached(["/usr/libexec/myos/welcome", "account", "password"])
            }
""")

# The search in Settings knows few words, and only English ones. "Sound settings", "second monitor" and "som" found nothing.
more = {}
for line in (ours / "settings-words.txt").read_text(encoding="utf-8").splitlines():
    if line and not line.startswith("#"):
        name, words = line.split(":", 1)
        more[name] = [word.strip().lower() for word in words.split(";") if word.strip()]
lines = json.loads(index.read_text(encoding="utf-8")) if index.is_file() else []
for line in lines:
    if line.get("section") in more:
        line["words"] = more.pop(line["section"])
        line["keywords"] = list(dict.fromkeys(line.get("keywords", []) + line["words"]))
if lines:
    index.write_text(json.dumps(lines, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
if more:
    warn(f"words for the search in Settings: {', '.join(more)}")
# One of these words, typed in full, means that page: "monitor" is not first of all the picture of the system monitor in the bar.
change("those words belong to an entry", "Services/SettingsSearchService.qml", "            keywords: t.keywords,\n", "            keywords: t.keywords,\n            words: item.words || [],\n")
change("those words come first", "Services/SettingsSearchService.qml", """            if (querySquash)
                labelScore = Math.max(labelScore, _labelScore(entry.labelSquash""", """            if (entry.words.includes(queryLower))
                labelScore = Math.max(labelScore, 9900);
            if (querySquash)
                labelScore = Math.max(labelScore, _labelScore(entry.labelSquash""")
# The app menu shows apps first, also those that only have that word in their description. So the page people asked for with one
# of those words goes up among them. An app with that word in its name (3000 and 1000 for being an app) stays above it.
change("the word says which page", "Services/AppSearchService.qml", """                categories: ["Settings"],
                keywords: r.keywords || [],
""", """                categories: ["Settings"],
                keywords: r.keywords || [],
                wholeWord: (r.words || []).includes(String(query).toLowerCase().trim()),
""")
change("that page comes first in the app menu", "Modals/DLauncherV2/Controller.qml", """            settingsItems[i]._preScored = 890 - i;
""", """            const first = i === 0 && settingsItems[i].wholeWord;
            settingsItems[i]._preScored = first ? 3900 : 890 - i;
            if (first)
                settingsItems[i].section = "apps";
""")
change("\"sound settings\" means \"sound\"", "Services/SettingsSearchService.qml", """        if (!queryLower)
            return [];
        if (_translatedCache.length === 0)
""", """        if (!queryLower)
            return [];
        var plain = queryLower.replace(/^(definições|configurações|ajustes|configuración|paramètres|réglages|einstellungen)( (de|da|do|das|dos|del|du|des|pour|für)( la| le| los| las)?)? /, "").replace(/ (settings|options|preferences|setup|einstellungen)$/, "");
        if (plain !== queryLower) {
            var found = _searchEntries(plain, maxResults);
            if (found.length > 0)
                return found;
        }
        if (_translatedCache.length === 0)
""")

# The app menu had a tab "Plugins", for what small additions to the desktop find. Those are in "All" too, and nobody knows that word.
change("no tab \"Plugins\"", "Modals/DLauncherV2/LauncherContent.qml", """                    mode: "files"
                },
                {
                    label: I18n.tr("Plugins"),
                    mode: "plugins"
                }
""", """                    mode: "files"
                }
""")
change("not on top either", "Modals/DLauncherV2/Components/LauncherSearchField.qml", """            "mode": "files"
        },
        {
            "label": I18n.tr("Plugins"),
            "mode": "plugins"
        }
""", """            "mode": "files"
        }
""")
change("nor with the keyboard", "Modals/DLauncherV2/Controller.qml", """var modes = ["all", "apps", "files", "plugins"];""", """var modes = ["all", "apps", "files"];""")

change("no \"Plugins\" in the right-click menu of the desktop", "Modules/DesktopContextMenu.qml", """            type: "item",
            icon: "extension",
            text: I18n.tr("Plugins"),
            action: () => PopoutService.openSettingsWithTab("plugins")
        }, {
""", "")

# "niri: config reloaded" after every change of the look. A mistake in there still gets a message. The switch stays in Settings.
change("no message after every change of the look", "Common/settings/SessionSpec.js", "    showConfigReloadToast: {\n        def: true", "    showConfigReloadToast: {\n        def: false")
change("the same in the other place", "Common/SessionData.qml", "property bool showConfigReloadToast: true", "property bool showConfigReloadToast: false")

# The part that checks passwords runs apart from everything else and knows no language, so its question is always in English.
change("\"Password\" in the window that asks for it", "Modals/PolkitAuthContent.qml",
       """(root.currentFlow?.inputPrompt ?? "").replace(/[\\s:]+$/, "")""",
       """(root.currentFlow?.inputPrompt ?? "").replace(/[\\s:]+$/, "").replace(/^Password$/, "")""")

# The same for a selected file in a window that is not in front, see the theme adw-gtk3 in 80-our-files.sh.
change("the colour of a selected file", "matugen/templates/gtk-colors.css", """@define-color theme_unfocused_selected_bg_color @accent_bg_color;
@define-color theme_unfocused_selected_fg_color @accent_fg_color;
""", """@define-color theme_unfocused_selected_bg_color @theme_selected_bg_color;
@define-color theme_unfocused_selected_fg_color @theme_selected_fg_color;
""")

print(f"Changes to the desktop: {problems} did not fit.")
