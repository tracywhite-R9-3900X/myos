// Gives Store.qml the app, and the answer to store-ask: the file in MYOS_ANSWER is there when it is a yes.
import QtQuick
import Quickshell
import Quickshell.Io

Store {
    id: view
    Component.onCompleted: { try { app = JSON.parse(Quickshell.env("MYOS_APP") || "") } catch (e) { done() } }
    onInstall: yes.running = true
    Process {
        id: yes
        command: ["/usr/bin/touch", "--", Quickshell.env("MYOS_ANSWER") || ""]
        onExited: view.done()
    }
}
