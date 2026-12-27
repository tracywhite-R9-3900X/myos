// Before the app store installs an app that its maker did not confirm: who may have packed it, and what it can reach.
// Only what people see. Calm words: many well-known apps are like that.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    // From store-check.py: name, from, confirmed (false, or null when that is not known), can, folders
    property var app: ({ name: "", confirmed: false, can: [], folders: [] })
    property real big: 1
    readonly property bool unknown: app.confirmed === null && app.from === "flathub"
    signal install
    signal done

    color: Shade.of("#0f0e1c")
    focus: true
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: root.done()
    Keys.onUpPressed: scroll.step(false)
    Keys.onDownPressed: scroll.step(true)
    Component.onCompleted: Qt.callLater(() => no.forceActiveFocus())

    readonly property var reach: !app.can ? [L.t("That could not be found out.")] : app.can.length === 0 ? [L.t("Only its own files")] : app.can.map(what => ({
        everything: L.t("Everything that you can reach yourself. No part is closed off."),
        files: L.t("All your files. It can also change and delete them."), read: L.t("All your files, but it cannot change them"),
        folders: L.t("These folders: %1", (app.folders || []).join(", ")), drives: L.t("Other drives and USB sticks"), devices: L.t("The camera, controllers and other things that are plugged in"),
        microphone: L.t("The microphone"), internet: L.t("The internet")
    })[what] || what)

    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 18 * root.big; wrapMode: Text.Wrap; lineHeight: 1.25; textFormat: Text.PlainText }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 18
            Rectangle {
                width: 64; height: 64; radius: 32; color: Shade.of("#5c4300")
                Text { anchors.centerIn: parent; text: "?"; color: Shade.of("#ffffff"); font.pixelSize: 34; font.weight: Font.Bold }
            }
            Text {
                text: root.unknown ? L.t("%1 could not be checked", root.app.name) : root.app.confirmed === null ? L.t("%1 is not from the usual place", root.app.name) : L.t("%1 is not confirmed by its maker", root.app.name)
                color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText
            }
            Body {
                width: parent.width
                text: root.unknown ? L.t("It comes from Flathub, like your other apps. But the list that says who made it did not load, so someone else may have packed it. Try again later, or go on when you know it.")
                    : root.app.confirmed === null ? L.t("It was not found on Flathub, where your other apps come from. Only go on when you trust the place that you got it from.")
                    : L.t("It comes from Flathub, like your other apps. But the people who make it did not confirm it, so someone else may have packed it. That is common, also for well-known apps.")
            }
            Body { width: parent.width; text: L.t("What it can reach:"); color: Shade.of("#ffffff") }
            Column {
                width: parent.width; spacing: 8
                Repeater {
                    model: root.reach
                    Row {
                        id: line
                        required property string modelData
                        width: parent.width; spacing: 14
                        Rectangle { width: 7; height: 7; radius: 3.5; color: Shade.of("#bba8ff"); y: 9 * root.big }
                        Body { width: parent.width - 21; text: line.modelData }
                    }
                }
            }
        }
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        spacing: 14
        PushButton { big: root.big; text: L.t("Install"); onClicked: root.install() }
        PushButton { id: no; big: root.big; strong: true; text: L.t("Do not install"); onClicked: root.done() }
    }
}
