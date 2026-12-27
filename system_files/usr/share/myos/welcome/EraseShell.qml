// Does what people choose in Erase.qml, with /usr/share/myos/erase-drive.py.
import QtQuick
import Quickshell.Io

Erase {
    id: view
    property string last // what the list looked like, so it is only drawn again when it changed
    property string empty // the part that was made
    readonly property var helper: ["/usr/bin/python3", "-I", "/usr/share/myos/erase-drive.py"]
    onPick: which => { drive = which; what = null; old = false; step = "sure"; looking.command = [...helper, "what", which.device]; looking.running = true }
    onErase: name => { step = "working"; erasing.command = [...helper, "erase", drive.device, drive.seq, old ? "old" : "any", name]; erasing.running = true }
    onShow: { opening.command = [...helper, "open", empty]; opening.running = true }
    Process {
        id: listing
        running: true
        command: [...view.helper, "list"]
        stdout: StdioCollector { onStreamFinished: if (text !== view.last) { view.last = text; try { view.drives = JSON.parse(text).drives } catch (e) { console.warn("Unknown which drives there are:", e) } } }
    }
    Timer { interval: 2000; repeat: true; running: view.step === "drives"; onTriggered: listing.running = true }
    Process {
        id: looking
        stdout: StdioCollector { onStreamFinished: { try { view.what = JSON.parse(text) } catch (e) { view.what = { names: [], more: 0, used: 0, locked: false, unknown: true } } if (view.what.error) { view.end = view.what.error; view.step = "end" } } }
    }
    Process {
        id: erasing
        stdout: StdioCollector { onStreamFinished: { let said = {}; try { said = JSON.parse(text) } catch (e) { console.warn("Erasing gave no answer:", e) } view.empty = said.device || ""; view.end = said.end || "failed"; view.last = ""; view.step = "end" } }
    }
    Process { id: opening; onExited: view.done() }
}
