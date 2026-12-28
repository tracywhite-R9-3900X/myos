// The welcome window. It shows Pages.qml and passes every choice to /usr/libexec/myos/welcome.
import QtQuick
import "words.js" as L
import Quickshell
import Quickshell.Io
import "shades.js" as Shade

ShellRoot {
    id: shell
    readonly property string helper: "/usr/libexec/myos/welcome"

    Process {
        running: true
        command: [shell.helper, "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const info = JSON.parse(text)
                    pages.osName = info.name; pages.style = info.style; pages.moving = info.moving
                    pages.appsComing = info.appsComing; pages.screens = info.screens
                } catch (e) { console.warn("No information for the welcome window:", e) }
            }
        }
    }
    Process {
        id: easierInfo
        running: true
        command: ["/usr/libexec/myos/easier", "info"]
        stdout: StdioCollector {
            onStreamFinished: { try { pages.easier = JSON.parse(text) } catch (e) { console.warn("Unknown what is on:", e) } }
        }
    }
    Process {
        id: easierSet
        // Ask what is on afterwards, so the switches always show the truth.
        onExited: code => { pages.problem = code === 0 ? "" : L.t("That did not work."); easierInfo.running = true }
    }
    Process {
        id: windows
        property string wanted
        command: ["myos", "windows", wanted]
        onExited: code => { if (code === 0) pages.style = wanted; else pages.problem = L.t("That did not work. Nothing was changed.") }
    }
    // It puts the old speed back by itself, unless it reads "keep". Also when this window is gone.
    Process {
        id: trying
        property bool kept: false
        stdinEnabled: true
        onStarted: { kept = false; pages.problem = ""; pages.seconds = 15 }
        onExited: code => {
            pages.seconds = 0
            if (kept && code === 0) pages.screens = pages.screens.slice(1)
            else if (kept || code !== 0) pages.problem = L.t("That did not work. Your screen is as it was before.")
        }
    }
    Timer {
        interval: 1000; repeat: true; running: pages.seconds > 0
        onTriggered: if (pages.seconds > 1) pages.seconds--; else trying.write("back\n")
    }

    FloatingWindow {
        id: window // "parent" of what is inside is not the window itself
        title: only === "bring" ? L.t("Bring my files over") : only === "fresh" ? L.t("Fresh start") : only === "games" ? L.t("Games") : only === "look" ? L.t("Windows and animations") : only === "check" ? L.t("Check for malware") : only === "store" ? L.t("Before you install it") : only === "repair" ? L.t("Fix a problem") : only === "updates" ? L.t("Updates") : only === "erase" ? L.t("Erase a USB drive") : only === "room" ? L.t("Make room") : only === "shortcuts" ? L.t("Shortcuts") : only === "account" ? L.t("Password, time zone and keyboard") : only === "driver" ? L.t("Graphics driver") : only === "emoji" ? L.t("Emoji") : only === "arch" ? L.t("Arch box") : Quickshell.env("MYOS_PAGE") === "easier" ? L.t("Easier to see and use") : L.t("Welcome")
        readonly property string only: ["bring", "fresh", "games", "look", "check", "store", "repair", "updates", "erase", "room", "shortcuts", "account", "driver", "emoji", "arch"].find(page => page === Quickshell.env("MYOS_PAGE")) || ""
        // Never bigger than the screen has room for: someone who needs everything very big must still reach the buttons.
        readonly property real across: Math.min(9999, ...Quickshell.screens.map(screen => screen.width)) - 40
        readonly property real down: Math.min(9999, ...Quickshell.screens.map(screen => screen.height)) - 80
        implicitWidth: Math.min(only === "emoji" ? 500 : 960, across); implicitHeight: Math.min(only === "emoji" ? 520 : 640, down)
        minimumSize: only === "emoji" ? Qt.size(380, 360) : Qt.size(Math.min(800, across), Math.min(560, down))
        color: Shade.of("#0f0e1c")
        onClosed: Qt.quit() // not "visible": that also changes when the window moves to another screen
        WindowBar { target: window; big: pages.big; onClose: Qt.quit() }
        Loader {
            anchors.fill: parent
            active: window.only === "bring"; focus: active
            sourceComponent: BringShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "fresh"; focus: active
            sourceComponent: FreshShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "games"; focus: active
            sourceComponent: GamesShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "look"; focus: active
            sourceComponent: LookShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "check"; focus: active
            sourceComponent: CheckShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "store"; focus: active
            sourceComponent: StoreShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "repair"; focus: active
            sourceComponent: RepairShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "updates"; focus: active
            sourceComponent: UpdatesShell { big: pages.big; osName: pages.osName; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "erase"; focus: active
            sourceComponent: EraseShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "room"; focus: active
            sourceComponent: RoomShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "account"; focus: active
            sourceComponent: AccountShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "driver"; focus: active
            sourceComponent: DriverShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "shortcuts"; focus: active
            sourceComponent: ShortcutsShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "emoji"; focus: active
            sourceComponent: EmojiShell { big: pages.big; onDone: Qt.quit() }
        }
        Loader {
            anchors.fill: parent
            active: window.only === "arch"; focus: active
            sourceComponent: ArchShell { big: pages.big; onDone: Qt.quit() }
        }
        Pages {
            id: pages
            anchors.fill: parent
            visible: window.only === ""; enabled: visible
            onPickStyle: style => { if (!windows.running) { windows.wanted = style; windows.running = true } }
            onTryScreen: (screen, option) => { trying.command = [shell.helper, "try-screen", screen.name, option.mode]; trying.running = true }
            onKeepScreen: { trying.kept = true; trying.write("keep\n") }
            onUndoScreen: trying.write("back\n")
            onSkipScreen: { pages.screens = pages.screens.slice(1); if (pages.screens.length === 0) pages.next() }
            onDone: Qt.quit()
            onBringFiles: { Quickshell.execDetached(["/usr/libexec/myos/welcome", "bring"]); Qt.quit() }
            onlyEasier: Quickshell.env("MYOS_PAGE") === "easier"
            page: onlyEasier ? 3 : 0
            onSetEasier: (what, value) => { if (!easierSet.running) { easierSet.command = ["/usr/libexec/myos/easier", "set", what, value]; easierSet.running = true } }
        }
    }
}
