// Does what people choose in Fresh.qml, with /usr/libexec/myos/fresh-start. It asks for the password.
import QtQuick
import "words.js" as L
import Quickshell.Io

Fresh {
    id: view
    onStart: apps => { problem = ""; busy = true; asking.command = ["pkexec", "/usr/libexec/myos/fresh-start", "ask", apps ? "apps" : "settings"]; asking.running = true }
    Process {
        id: asking
        // 126 and 127: no password was given.
        onExited: code => { view.busy = code === 0; view.problem = code === 0 ? "" : code === 126 || code === 127 ? L.t("Without your password nothing happens.") : L.t("That did not work. Nothing was changed.") }
    }
}
