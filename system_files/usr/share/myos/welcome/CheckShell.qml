// Runs the check for Check.qml, with malware.py. When a program is being opened, the answer is already there.
import QtQuick
import "words.js" as L
import Quickshell
import Quickshell.Io

Check {
    id: view
    readonly property string tool: "/usr/share/myos/malware.py"
    readonly property var files: (Quickshell.env("MYOS_FILES") || "").split("\n").filter(file => file !== "")
    subject: files.length > 0 ? files[0] : ""
    Component.onCompleted: {
        try { found = JSON.parse(Quickshell.env("MYOS_FOUND") || ""); opening = true } catch (e) { looking.running = true }
    }
    onOpenAnyway: { Quickshell.execDetached(["/usr/bin/python3", "-I", tool, "open", found.program]); done() }
    onTrash: { problem = ""; throwing.running = true }
    Process {
        id: looking
        command: ["/usr/bin/python3", "-I", view.tool, "look", ...view.files]
        stdout: StdioCollector {
            onStreamFinished: { try { view.found = JSON.parse(text) } catch (e) { view.found = { result: "failed" } } }
        }
    }
    Process {
        id: throwing
        // When someone wanted to open a program, that program. Otherwise the file in which it was found.
        command: ["/usr/bin/gio", "trash", "--", view.found.program || view.found.file || ""]
        onExited: code => { view.trashed = code === 0; view.problem = code === 0 ? "" : L.t("That did not work.") }
    }
}
