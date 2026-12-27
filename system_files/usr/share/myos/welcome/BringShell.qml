// Does what people choose in Bring.qml, with /usr/share/myos/bring-files.py.
import QtQuick
import "words.js" as L
import Quickshell
import Quickshell.Io

Bring {
    id: view
    readonly property var helper: ["/usr/bin/python3", "-I", "/usr/share/myos/bring-files.py"]
    property string home

    Component.onCompleted: now.running = true
    onLook: { problem = ""; people = []; step = "drives"; busy = true; count.running = false; finding.running = true }
    onOpen: drive => {
        problem = ""
        if (drive.locked) { problem = L.t("Open this drive in the file manager first, with its password or recovery key. Then look again."); return }
        busy = true; opening.command = helper.concat(["open", drive.device]); opening.running = true
    }
    onPick: person => {
        home = person.home; problem = ""; things = []; off = {}; counting = true; step = "what"
        count.command = helper.concat(["count", home]); count.running = true
    }
    onCopy: what => { problem = ""; progress = { state: "counting" }; step = "copying"; starting.command = helper.concat(["start", home], what); starting.running = true }
    onStop: { stopping.running = true }
    onShowFiles: { Quickshell.execDetached(["thunar", Quickshell.env("HOME")]); done() }

    function answer(text) { try { return JSON.parse(text) } catch (e) { console.warn("No answer:", e); return null } }

    // How far it is, also when it was started by a window that is closed by now.
    Process {
        id: now
        command: view.helper.concat(["state"])
        stdout: StdioCollector {
            onStreamFinished: {
                const state = view.answer(text) || { state: "none" }
                const runs = ["counting", "copying", "bookmarks"].includes(state.state)
                if (runs) { view.progress = state; view.step = "copying" }
                else if (view.step === "copying") { view.progress = state; view.step = "end" }
                else if (!finding.running && view.step === "drives" && view.drives.length === 0) view.look()
            }
        }
    }
    Timer { interval: 700; repeat: true; running: view.step === "copying" && !starting.running; onTriggered: now.running = true }
    Process {
        id: starting
        onExited: code => { if (code !== 0) { view.step = "what"; view.problem = L.t("That did not work. Nothing was copied.") } }
    }
    Process { id: stopping; command: view.helper.concat(["stop"]) }
    Process {
        id: finding
        command: view.helper.concat(["drives"])
        stdout: StdioCollector { onStreamFinished: { view.drives = view.answer(text) || []; view.busy = false } }
    }
    Process {
        id: opening
        stdout: StdioCollector {
            onStreamFinished: {
                const found = view.answer(text) || { error: "broken" }
                view.busy = false
                if (found.error) view.problem = ({ refused: L.t("Without the password, this drive stays closed."), gone: L.t("That drive is gone. Look again.") })[found.error] || L.t("This drive could not be opened.")
                else if (found.people.length === 0) view.problem = L.t("There are no personal files on that drive.")
                else if (found.people.length === 1 && !found.people[0].closed) view.pick(found.people[0])
                else { view.people = found.people; view.step = "people" }
            }
        }
    }
    Process {
        id: count
        stdout: SplitParser {
            onRead: line => {
                const one = view.answer(line)
                if (one === null) return
                if (one.what === "") { view.room = one.free; view.counting = false }
                else view.things = view.things.concat([one])
            }
        }
        onExited: view.counting = false
    }
}
