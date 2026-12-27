// Does what people choose in Repair.qml, with /usr/libexec/myos/repair.
import QtQuick
import Quickshell
import Quickshell.Io

Repair {
    id: view
    readonly property string helper: "/usr/libexec/myos/repair"
    function start(what, command) {
        if (busy) return
        busy = what; act.command = command; act.running = true
    }
    function remember(what, answer) { const all = Object.assign({}, results); all[what] = answer; results = all }
    onRepair: what => start(what, what === "go-back" ? ["pkexec", "/usr/libexec/myos/go-back"] : [helper, what])
    onUse: output => start("sound", [helper, "sound-to", output])
    onCloseWindow: id => start("windows", [helper, "close", id])
    onOpenFile: file => Quickshell.execDetached(["xdg-open", file])
    onMenu: section => Quickshell.execDetached(["dms", "ipc", "call", "control-center", "openWith", section])
    onOpenPage: page => { Quickshell.execDetached(["/usr/libexec/myos/welcome", page]); done() }
    onOpenWeb: address => Quickshell.execDetached(["xdg-open", address])
    Component.onCompleted: if (Quickshell.env("MYOS_HANGS")) repair("windows") // came here with Ctrl + Alt + Delete
    Process {
        running: true
        command: [view.helper, "info"]
        stdout: StdioCollector { onStreamFinished: { try { view.earlier = JSON.parse(text).earlier } catch (e) { console.warn("Unknown whether there is another version:", e) } } }
    }
    Process {
        id: act
        stdout: StdioCollector { id: said }
        onExited: code => {
            const what = view.busy
            let answer = {}
            try { answer = JSON.parse(said.text) } catch (e) { if (what !== "go-back") console.warn("No answer from", what, e) }
            view.busy = ""
            // 126 and 127: no password was given.
            if (what === "go-back") answer = { result: code === 0 ? "" : code === 126 || code === 127 ? "password" : "failed" }
            if (answer.windows) view.windows = answer.windows
            else view.remember(what, answer)
        }
    }
}
