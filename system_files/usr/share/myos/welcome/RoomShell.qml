// Does what people choose in Room.qml, with /usr/share/myos/make-room.py.
import QtQuick
import "words.js" as L
import Quickshell.Io

Room {
    id: view
    readonly property var helper: ["/usr/bin/python3", "-I", "/usr/share/myos/make-room.py"]
    readonly property var opens: ({ downloads: () => ["gio", "open", info.downloads], steam: () => ["gtk-launch", "com.valvesoftware.Steam"], heroic: () => ["gtk-launch", "com.heroicgameslauncher.hgl"], apps: () => ["gtk-launch", "io.github.kolunmi.Bazaar"] })
    onAct: what => {
        problem = ""; sure = ""
        // Started by the desktop, so it stays open when this window closes.
        if (opens[what]) { opening.command = ["niri", "msg", "action", "spawn", "--", ...opens[what]()]; opening.running = true; return }
        busy = what; deleted = false; doing.command = [...helper, what]; doing.running = true
    }
    onRemove: path => { problem = ""; sure = ""; busy = path; deleted = true; doing.command = [...helper, "delete", path]; doing.running = true }
    onShow: path => { opening.command = [...helper, "show", path]; opening.running = true }
    Process {
        id: looking
        running: true
        command: ["nice", ...view.helper, "look"]
        stdout: StdioCollector { onStreamFinished: { try { view.info = JSON.parse(text) } catch (e) { console.warn("Unknown what fills the drive:", e); view.problem = L.t("That did not work.") } view.busy = "" } }
    }
    Process {
        id: doing
        onExited: code => { if (code !== 0) { view.problem = L.t("That did not work."); view.deleted = false } looking.running = true }
    }
    Process { id: opening }
}
