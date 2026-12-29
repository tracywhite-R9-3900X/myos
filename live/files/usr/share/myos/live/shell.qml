// The first window when started from the ISO. It shows Start.qml.
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    // Read before anything is drawn, or the page says " is installed" for a moment.
    FileView { id: system; path: "/etc/os-release"; blockLoading: true }
    Process {
        id: language
        running: true
        command: ["/usr/libexec/myos/live-language"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const said = JSON.parse(text); start.words = said.words; start.language = said.language } catch (e) { console.warn("No texts:", e) }
            }
        }
    }
    Process {
        id: list
        running: true
        command: ["/usr/libexec/myos/live-keyboard", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const answer = JSON.parse(text)
                    start.keyboard = answer.now; start.two = answer.two; start.keyboards = answer.all
                } catch (e) { console.warn("Unknown which keyboards there are:", e) }
            }
        }
    }
    Process {
        running: true
        command: ["/usr/libexec/myos/live-graphics", "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    start.graphics = JSON.parse(text)
                } catch (e) { console.warn("Unknown which graphics card this is:", e) }
            }
        }
    }
    Process {
        id: change
        onExited: code => { start.problem = code === 0 ? "" : "That keyboard did not work. Nothing was changed."; list.running = true }
    }
    // Before the installer: does another system fill the drive? Then a page of ours can make room. The installer cannot do that for
    // btrfs, and for the others it shows a tiny button for it next to one that deletes everything.
    Process {
        id: look
        running: Quickshell.env("MYOS_ROOM") === "1"
        command: ["sudo", "python3", "-I", "/usr/share/myos/live/room.py", "info"]
        stdout: StdioCollector { id: drives }
        onExited: code => {
            let found = { ask: false }
            try { found = JSON.parse(drives.text) } catch (e) { console.warn("Unknown what is on the drives:", e) }
            if (code === 0 && found.ask) { room.parts = found.parts; room.need = found.need; room.start = found.start; start.room = true }
            else install.running = true
        }
    }
    Process {
        id: make
        property string last
        // On its own: closing the window must not stop it halfway, and the PC must not fall asleep.
        function begin(part, size) {
            last = ""; room.problem = ""; room.progress = 0; room.made = part; room.working = part
            command = ["sudo", "systemd-run", "--quiet", "--pipe", "--wait", "--collect", "--unit=myos-room",
                "systemd-inhibit", "--what=sleep:shutdown:handle-lid-switch", "--who=Installer", "--why=Making room",
                "python3", "-I", "/usr/share/myos/live/room.py", "make", part, String(Math.floor(size))]
            running = true
        }
        stdout: SplitParser {
            onRead: line => {
                try {
                    const said = JSON.parse(line)
                    if (said.progress !== undefined) room.progress = said.progress
                    if (said.problem) make.last = said.problem
                    if (said.done) { make.last = "done"; room.free = said.room }
                } catch (e) { console.warn("Did not understand:", line) }
            }
        }
        onExited: { room.working = ""; if (last !== "done") room.problem = last || "failed" }
    }
    Process {
        id: install
        command: ["/usr/libexec/myos/live-install"]
        onExited: code => { if (code === 0) Qt.quit(); else start.problem = "The installer is already open, or it did not start." }
    }
    Process {
        id: restart
        command: ["systemctl", "reboot"]
        onExited: code => { if (code !== 0) start.problem = "That did not work. Hold the power button of the PC until it is off, then switch it on again." }
    }
    FloatingWindow {
        title: start.installed ? start.t("Installed") : !start.room ? start.t("Welcome") : room.free > 0 ? start.t("Room is made") : start.t("Make room")
        implicitWidth: 960; implicitHeight: 640
        minimumSize: Qt.size(800, 560)
        color: "#0f0e1c"
        onClosed: Qt.quit()
        Start {
            id: start
            anchors.fill: parent
            osName: (/^NAME="?([^"\n]*)/m.exec(system.text()) || ["", ""])[1]
            opening: install.running || look.running
            // The same window, after the installer: see live-install.
            installed: Quickshell.env("MYOS_INSTALLED") === "1"
            onRestart: restart.running = true
            onInstall: { problem = ""; if (!install.running && !look.running) look.running = true }
            onLook: Qt.quit()
            onPickLanguage: code => { if (!language.running) { language.command = ["/usr/libexec/myos/live-language", code]; language.running = true } }
            onPickKeyboard: code => { if (!change.running) { change.command = ["/usr/libexec/myos/live-keyboard", "set", code]; change.running = true } }
        }
        Room {
            id: room
            anchors.fill: parent
            visible: start.room
            osName: start.osName
            words: start.words
            onVisibleChanged: if (visible) forceActiveFocus()
            onMake: (part, size) => { if (!make.running) make.begin(part, size) }
            onGo: { start.room = false; start.problem = ""; install.running = true }
            onBack: start.room = false
        }
    }
}
