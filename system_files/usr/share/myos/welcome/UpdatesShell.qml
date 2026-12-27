// Does what people choose in Updates.qml, with /usr/libexec/myos/updates.
import QtQuick
import "words.js" as L
import Quickshell.Io

Updates {
    id: view
    onLook: { problem = ""; asked = true; start(["systemctl", "start", "--no-block", "myos-look-for-updates.service"]) }
    onRestart: start(["systemctl", "reboot"])
    onGoBack: start(["pkexec", "/usr/libexec/myos/go-back"])
    onAutomatic: on => start(on ? ["systemctl", "start", "myos-updates-on.service"] : ["pkexec", "/usr/libexec/myos/updates", "set", "off"])
    function start(command) { if (!act.running) { problem = ""; act.command = command; act.running = true } }
    Process {
        id: read
        running: true
        command: ["/usr/libexec/myos/updates", "info"]
        stdout: StdioCollector { onStreamFinished: { try { view.info = JSON.parse(text) } catch (e) { console.warn("Unknown how the updates stand:", e) } view.asked = false } }
    }
    Process {
        id: act
        // 126 and 127: no password was given.
        onExited: code => { if (code !== 0) { view.asked = false; view.problem = code === 126 || code === 127 ? L.t("Without your password nothing happens.") : L.t("That did not work.") } read.running = true }
    }
    Timer { interval: view.info && view.info.looking ? 3000 : 20000; repeat: true; running: true; onTriggered: read.running = true }
}
