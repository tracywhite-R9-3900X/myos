// Does what people choose in Fresh.qml, with /usr/libexec/myos/fresh-start. It asks for the password.
import QtQuick
import "words.js" as L
import Quickshell
import Quickshell.Io

Fresh {
    id: view
    // The desktop is what asks for the password. When it does not run, a terminal does that: see RepairShell.qml.
    readonly property var terminal: Quickshell.env("MYOS_EMPTY") ? ["foot", "--app-id=org.myos.failed"] : []
    readonly property string helper: "/usr/libexec/myos/fresh-start"
    function ask(what) { problem = ""; busy = true; asking.command = terminal.concat(["pkexec", helper, "ask", what]); asking.running = true }
    onStart: apps => ask(apps ? "apps" : "settings")
    onGoBack: ask("undo")
    Process {
        running: true
        command: [view.helper, "info"]
        stdout: StdioCollector { onStreamFinished: { try { view.undo = JSON.parse(text).undo } catch (e) { console.warn("Unknown whether there is something to undo:", e) } } }
    }
    Process {
        id: asking
        // 126 and 127: no password was given.
        onExited: code => { view.busy = code === 0; view.problem = code === 0 ? "" : code === 126 || code === 127 ? L.t("Without your password nothing happens.") : L.t("That did not work. Nothing was changed.") }
    }
}
