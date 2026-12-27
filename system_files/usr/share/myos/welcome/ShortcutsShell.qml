// Fills Shortcuts.qml with what /usr/share/myos/shortcuts.py finds.
import QtQuick
import Quickshell.Io

Shortcuts {
    id: view
    Process {
        running: true
        command: ["/usr/bin/python3", "-I", "/usr/share/myos/shortcuts.py"]
        stdout: StdioCollector { onStreamFinished: { try { view.groups = JSON.parse(text) } catch (e) { console.warn("Unknown which shortcuts there are:", e) } } }
    }
}
