// Does what people choose in Driver.qml, with /usr/libexec/myos/graphics-driver. It asks for the password.
import QtQuick
import "words.js" as L
import Quickshell
import Quickshell.Io

Driver {
    id: view
    onAllow: { problem = ""; busy = true; asking.running = true }
    onRestart: Quickshell.execDetached(["systemctl", "reboot"])
    onOpenPage: page => { Quickshell.execDetached(["/usr/libexec/myos/welcome", page]); done() }
    Process {
        id: read
        running: true
        command: ["/usr/libexec/myos/graphics-driver", "info"]
        stdout: StdioCollector { onStreamFinished: { try { view.info = JSON.parse(text) } catch (e) { console.warn("Unknown how the driver is doing:", e) } } }
    }
    Process {
        id: asking
        command: ["pkexec", "/usr/libexec/myos/graphics-driver", "allow"]
        stdout: StdioCollector { id: said }
        // 126 and 127: no password was given.
        onExited: code => {
            view.busy = false
            if (code === 0) { view.number = said.text.trim(); forget.running = true }
            else view.problem = code === 126 || code === 127 ? L.t("Without your password nothing happens.") : L.t("That did not work.")
            read.running = true
        }
    }
    // After the restart, a message says at once how it went.
    Process { id: forget; command: ["sh", "-c", "mkdir -p ~/.local/state/myos && echo asked >~/.local/state/myos/graphics-driver"] }
}
