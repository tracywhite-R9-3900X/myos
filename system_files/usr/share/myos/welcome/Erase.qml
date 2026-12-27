// "Erase a USB drive": empties a stick, an outside drive or a memory card. Only what people see: EraseShell.qml does the work.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property string step: "drives" // drives, sure, working, end
    property var drives: null // [{device, seq, size, card, names, model, closed}]
    property var drive: null
    property var what: null // {names, more, used, locked, unknown}
    property bool old: false // for old TVs and cars
    property string end // done, or why not
    property real big: 1
    signal pick(var drive)
    signal erase(string name)
    signal show
    signal done

    color: Shade.of("#0f0e1c")
    focus: true
    onDrivesChanged: if (step === "drives") root.forceActiveFocus() // the lines are new ones
    onStepChanged: { root.forceActiveFocus(); if (step === "sure") no.forceActiveFocus() }
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: if (step !== "working") root.done()
    function size(bytes) { return bytes >= 1e12 ? (bytes / 1e12).toFixed(1) + " TB" : bytes >= 1e10 ? Math.round(bytes / 1e9) + " GB" : bytes >= 1e9 ? (bytes / 1e9).toFixed(1) + " GB" : bytes >= 1e6 ? Math.round(bytes / 1e6) + " MB" : L.t("less than 1 MB") }
    function title(d) { return d.names.length ? d.names.join(", ") : d.model || (d.card ? L.t("Memory card") : L.t("USB drive")) }
    function about(d) { return (d.names.length && d.model ? d.model + ", " : "") + size(d.size) }

    component Title: Text { color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; maximumLineCount: 2; elide: Text.ElideRight }
    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 17 * root.big; width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.2; textFormat: Text.PlainText }
    component Choice: Rectangle {
        id: choice
        property string title
        property string text
        property bool on: false
        signal clicked
        width: parent.width; height: words.height + 26; radius: 14
        color: on ? Shade.of("#2a2350") : area.containsMouse || activeFocus ? Shade.of("#25223f") : Shade.of("#1b1930")
        border.width: activeFocus ? 3 : on ? 2 : 1; border.color: activeFocus ? Shade.of("#ffffff") : on ? Shade.of("#bba8ff") : Shade.of("#3b3852")
        activeFocusOnTab: visible && enabled
        opacity: enabled ? 1 : 0.5
        Accessible.role: Accessible.Button
        Accessible.name: title
        Accessible.description: text
        Accessible.onPressAction: clicked()
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: choice.clicked() }
        Column {
            id: words
            anchors { left: parent.left; right: parent.right; margins: 18; verticalCenter: parent.verticalCenter }
            spacing: 3
            Text { text: choice.title; color: Shade.of("#ffffff"); font.pixelSize: 18 * root.big; font.weight: Font.DemiBold; width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText }
            Text { text: choice.text; color: Shade.of("#c9c4dd"); font.pixelSize: 15 * root.big; width: parent.width; wrapMode: Text.WordWrap; visible: text !== ""; textFormat: Text.PlainText }
        }
    }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 14
            // 1. Which one
            Title { visible: root.step === "drives"; text: L.t("Which one do you want to erase?") }
            Body {
                visible: root.step === "drives" && root.drives !== null
                text: root.drives && root.drives.length ? L.t("Only drives outside the PC are here. Nothing happens yet.") : L.t("None found. Plug in the USB stick, USB drive or memory card.")
            }
            Repeater {
                model: root.step === "drives" && root.drives ? root.drives : []
                Choice {
                    required property var modelData
                    enabled: !modelData.closed
                    title: root.title(modelData)
                    text: root.about(modelData) + (modelData.closed ? ". " + L.t("It is locked. Look for a small switch on its side.") : "")
                    onClicked: root.pick(modelData)
                }
            }
            // 2. Really
            Title { visible: root.step === "sure"; text: root.drive ? L.t("Erase %1?", root.title(root.drive)) : "" }
            Body { visible: root.step === "sure"; color: Shade.of("#ffb4ab"); text: root.drive ? L.t("Everything on it will be gone, and there is no way back.") + " (" + root.about(root.drive) + ")" : "" }
            Rectangle {
                visible: root.step === "sure"
                width: parent.width; height: there.height + 28; radius: 14; color: Shade.of("#1b1930")
                Column {
                    id: there
                    anchors { left: parent.left; right: parent.right; margins: 18; verticalCenter: parent.verticalCenter }
                    spacing: 4
                    Text { text: L.t("What is on it now"); color: Shade.of("#ffffff"); font.pixelSize: 18 * root.big; font.weight: Font.DemiBold }
                    Body {
                        font.pixelSize: 16 * root.big; maximumLineCount: 4; elide: Text.ElideRight
                        text: !root.what ? L.t("Looking...") : root.what.names.length ? root.what.names.join(", ") + (root.what.more ? " " + L.t("and %1 more", root.what.more) : "") + " (" + root.size(root.what.used) + ")"
                            : root.what.locked ? L.t("It is locked with a password, so nobody can see that here.") : root.what.unknown ? L.t("It cannot be read. It is broken, or from another kind of device.") : L.t("Nothing")
                    }
                }
            }
            Choice { visible: root.step === "sure"; on: !root.old; title: L.t("For everything"); text: L.t("PCs, Macs, phones and newer TVs. Files can have any size."); onClicked: root.old = false }
            Choice { visible: root.step === "sure"; on: root.old; title: L.t("For old TVs, cars and consoles"); text: L.t("Old devices can read it, but a file cannot be bigger than 4 GB."); onClicked: root.old = true }
            Row {
                visible: root.step === "sure"; spacing: 14; width: parent.width
                Text { id: called; anchors.verticalCenter: parent.verticalCenter; text: L.t("Its new name"); color: Shade.of("#ffffff"); font.pixelSize: 17 * root.big }
                Rectangle {
                    width: Math.min(300 * root.big, parent.width - called.width - 14); height: 44 * root.big; radius: height / 2; color: Shade.of("#1b1930"); border.width: field.activeFocus ? 2 : 1; border.color: field.activeFocus ? Shade.of("#bba8ff") : Shade.of("#8a85a3")
                    TextInput {
                        id: field
                        anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                        activeFocusOnTab: visible
                        verticalAlignment: TextInput.AlignVCenter; clip: true; maximumLength: 11; text: "USB"; selectByMouse: true
                        color: Shade.of("#ffffff"); selectionColor: Shade.of("#6750d0"); font.pixelSize: 17 * root.big
                        Accessible.role: Accessible.EditableText; Accessible.name: called.text
                    }
                }
            }
            // 3. Busy
            Title { visible: root.step === "working"; text: L.t("Erasing...") }
            Body { visible: root.step === "working"; text: L.t("Leave it plugged in. This takes seconds, with old ones a few minutes.") }
            // 4. How it went
            Title { visible: root.step === "end"; text: root.end === "done" ? L.t("It is empty and ready") : L.t("That did not work.") }
            Body {
                visible: root.step === "end"
                text: ({ done: L.t("Before you pull it out, press the arrow next to its name in the file manager."), gone: L.t("It is not plugged in any more. Plug it in and start again."),
                         busy: L.t("A program still uses it. Close the program, or restart the PC, and try again. Nothing was changed."), refused: L.t("Without your password nothing happens."),
                         closed: L.t("It is locked. Look for a small switch on its side.") })[root.end] || L.t("The drive may be broken. Try another USB port. If that changes nothing, do not trust it with your files.")
            }
        }
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        spacing: 14
        PushButton { id: no; visible: root.step !== "working"; big: root.big; text: root.step === "end" ? L.t("Close") : L.t("Not now"); onClicked: root.done() }
        PushButton { visible: root.step === "sure"; big: root.big; strong: true; color: Shade.of("#ffb4ab"); text: L.t("Erase it"); onClicked: root.erase(field.text) }
        PushButton { visible: root.step === "end" && root.end === "done"; big: root.big; strong: true; text: L.t("Open it"); onClicked: root.show() }
        PushButton { visible: root.step === "end" && root.end !== "done"; big: root.big; text: L.t("Back"); onClicked: root.step = "drives" }
    }
}
