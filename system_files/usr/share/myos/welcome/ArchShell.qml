// Does what people choose in Arch.qml, with /usr/share/myos/arch-box.py.
import QtQuick
import "words.js" as L
import Quickshell
import Quickshell.Io

Arch {
    id: view
    function box(...words) { return ["/usr/bin/python3", "-I", "/usr/share/myos/arch-box.py", ...words] }
    function run(...words) { if (act.running) return; act.command = box(...words); act.running = true }
    onSetUp: run("work", "set-up")
    onLook: name => run("work", "look", name)
    onAdd: name => run("work", "add", name)
    onRemove: name => run("remove", name)
    onRemoveAll: run("remove-all")
    onStop: run("stop")
    // Its own scope, so that it stays open when this window closes.
    onOpen: name => Quickshell.execDetached(["systemd-run", "--user", "--scope", "--quiet", "--collect", ...box("open", name)])
    onOpenWeb: Quickshell.execDetached(["xdg-open", "https://aur.archlinux.org/packages?SB=p&SO=d"])
    Process {
        id: state
        running: true
        command: view.box("info")
        stdout: StdioCollector { onStreamFinished: { try { view.info = JSON.parse(text) } catch (e) { console.warn("Unknown what is there:", e) } } }
    }
    Process { id: act; onExited: state.running = true }
    Timer { interval: 2000; repeat: true; running: view.busy; onTriggered: state.running = true }
}
