// "Fresh start": the system and its settings like new, personal files stay. Only what people see.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property bool apps: false
    property bool busy: false
    property string problem
    property real big: 1
    signal start(bool apps)
    signal done

    color: Shade.of("#0f0e1c")
    focus: true
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: root.done()

    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 17 * root.big; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2 }
    component Part: Rectangle {
        property string title
        property string text
        width: parent.width; height: words.height + 28; radius: 14; color: Shade.of("#1b1930")
        Column {
            id: words
            anchors { left: parent.left; right: parent.right; margins: 18; verticalCenter: parent.verticalCenter }
            spacing: 4
            Text { text: parent.parent.title; color: Shade.of("#ffffff"); font.pixelSize: 18 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
            Body { text: parent.parent.text; font.pixelSize: 16 * root.big }
        }
    }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 14
            Text { text: L.t("Fresh start"); color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold }
            Body { text: L.t("For when something is wrong and you do not know what. It takes a restart.") }
            Part { title: L.t("This stays"); text: L.t("Your files, your account and password, Wi-Fi, printers, language and keyboard.") }
            Part { title: L.t("This is like new"); text: L.t("The look, the shortcuts and all settings. Your old ones go into the folder \"Old settings\".") }
            Toggle {
                id: appsToo
                width: parent.width; big: root.big; on: root.apps
                title: L.t("Apps like new too")
                text: L.t("Removes the apps and Windows programs you added. Logins and game progress go into that folder too.")
                onToggled: on => root.apps = on
            }
        }
    }
    Text {
        anchors { left: parent.left; right: buttons.left; verticalCenter: buttons.verticalCenter; leftMargin: 40; rightMargin: 20 }
        text: root.problem; visible: text !== ""; color: Shade.of("#ffb4ab"); font.pixelSize: 16 * root.big; wrapMode: Text.WordWrap
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        spacing: 14
        PushButton { big: root.big; text: L.t("Not now"); onClicked: root.done() }
        PushButton { big: root.big; strong: true; text: L.t("Restart and start fresh"); enabled: !root.busy; onClicked: root.start(root.apps) }
    }
}
