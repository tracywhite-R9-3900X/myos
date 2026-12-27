// Does what people choose in Account.qml, with /usr/share/myos/my-account.py.
import QtQuick
import "words.js" as L
import Quickshell
import Quickshell.Io

Account {
    id: view
    property bool opened: false // at the place that was asked for: only once
    Component.onCompleted: if (Quickshell.env("MYOS_STEP") === "password") Qt.callLater(() => step = "password")
    readonly property var helper: ["/usr/bin/python3", "-I", "/usr/share/myos/my-account.py"]
    readonly property var reasons: ({ wrong: L.t("That is not the password you have now."), weak: L.t("The new one is too easy to guess. Make it longer, or use a few words that do not belong together."),
        same: L.t("The new one is too much like the old one.") })
    // Through a pipe: what is in a command line, every program on the PC can read.
    onChange: (old, fresh) => { step = "working"; changing.secret = JSON.stringify([old, fresh]) + "\n"; changing.running = true }
    onChoose: zone => { setting.command = [...helper, "zone", zone]; setting.running = true }
    onPick: keyboard => { setting.command = [...helper, "keyboard", keyboard]; setting.running = true }
    Process {
        id: looking
        running: true
        command: [...view.helper, "keyboards"]
        stdout: StdioCollector { onStreamFinished: { try { const said = JSON.parse(text); view.keyboards = said.keyboards; view.keyboard = said.keyboard; if (Quickshell.env("MYOS_STEP") === "keyboard") view.step = "keyboard" } catch (e) { console.warn("Unknown which keyboards there are:", e) } } }
    }
    Process {
        id: listing
        running: true
        command: [...view.helper, "zones"]
        stdout: StdioCollector { onStreamFinished: { try { const said = JSON.parse(text); view.zones = said.zones; view.zone = said.zone; if (Quickshell.env("MYOS_STEP") === "zone" && !view.opened) { view.opened = true; view.step = "zone" } } catch (e) { console.warn("Unknown which time zones there are:", e) } } }
    }
    Process {
        id: changing
        property string secret
        command: [...view.helper, "password"]
        stdinEnabled: true
        onStarted: { write(secret); secret = "" }
        stdout: StdioCollector { onStreamFinished: { const end = text.trim(); if (end === "done") view.step = "done"; else view.refuse(view.reasons[end] || L.t("That did not work. Nothing was changed."), end === "weak" || end === "same") } }
    }
    Process {
        id: setting
        stdout: StdioCollector { onStreamFinished: view.two = text.trim() === "two" }
        onExited: code => { if (code === 0) { if (view.step === "keyboard") { view.keyboard = command[command.length - 1]; view.step = "try" } else { view.step = "start"; listing.running = true } } else { view.problem = ""; view.problem = L.t("That did not work. Nothing was changed.") } }
    }
}
