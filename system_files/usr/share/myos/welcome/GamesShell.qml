// Does what people choose in Games.qml, with /usr/libexec/myos/games.
import QtQuick
import "words.js" as L
import Quickshell
import Quickshell.Io

Games {
    id: view
    readonly property string helper: "/usr/libexec/myos/games"
    onInstall: app => { problem = ""; act.command = [helper, "get", app]; act.running = true }
    onOpenPage: page => { Quickshell.execDetached(["/usr/libexec/myos/welcome", page]); done() }
    onOpen: app => { Quickshell.execDetached(["gtk-launch", app === "steam" ? "com.valvesoftware.Steam" : "com.heroicgameslauncher.hgl"]); done() }
    onChoose: (what, on) => { if (act.running) return; problem = ""; fpsComing = what === "fps" && on; act.command = [helper, what, on ? "on" : "off"]; act.running = true }
    onOpenDrive: device => { if (act.running) return; problem = ""; opening = device; act.command = [helper, "open", device]; act.running = true }
    Process {
        id: look
        running: true
        command: [view.helper, "info"]
        stdout: StdioCollector { onStreamFinished: { try { view.info = JSON.parse(text) } catch (e) { console.warn("Unknown what is there:", e) } } }
    }
    Process {
        id: act
        // Ask what is true afterwards, so this window always shows the truth.
        onExited: code => { if (code !== 0) view.problem = L.t("That did not work."); view.opening = ""; view.fpsComing = false; look.running = true }
    }
    // Something is being installed: look now and then whether it is done.
    Timer { interval: 3000; repeat: true; running: view.info !== null && (view.info.steam === "coming" || view.info.heroic === "coming"); onTriggered: look.running = true }
}
