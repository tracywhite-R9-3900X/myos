// "Games": the apps for games with one click each, and what happens while one runs. Only what people see.
import QtQuick
import "keys.js" as Keyboard

Rectangle {
    id: root
    property var info: null // {steam, heroic: "no" | "coming" | "yes", mode, drives, graphics, room}
    property string problem
    property real big: 1
    signal install(string app)
    signal open(string app)
    signal choose(string what, bool on)
    signal done

    color: "#0f0e1c"
    focus: true
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: root.done()

    component Body: Text { color: "#c9c4dd"; font.pixelSize: 17 * root.big; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2 }
    component App: Rectangle {
        id: line
        property string app
        property string title
        property string text
        readonly property string is: root.info ? root.info[app] : ""
        width: parent.width; height: Math.max(words.height, button.height) + 28; radius: 14; color: "#1b1930"
        Column {
            id: words
            anchors { left: parent.left; right: button.left; leftMargin: 18; rightMargin: 18; verticalCenter: parent.verticalCenter }
            spacing: 4
            Text { text: line.title; color: "#ffffff"; font.pixelSize: 18 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
            Body { text: line.is === "coming" ? "It is being installed. You can close this window, a message tells you when it is ready." : line.text; font.pixelSize: 16 * root.big }
        }
        PushButton {
            id: button
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            big: root.big; strong: line.is === "no" && line.app === "steam"
            text: line.is === "yes" ? "Open" : line.is === "coming" ? "Installing..." : "Install"
            Accessible.name: text + " " + line.title
            enabled: line.is === "yes" || line.is === "no"
            onClicked: line.is === "yes" ? root.open(line.app) : root.install(line.app)
            onActiveFocusChanged: if (activeFocus) scroll.show(line)
        }
    }

    Flickable {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; bottomMargin: 16 }
        contentHeight: all.height; clip: contentHeight > height; interactive: contentHeight > height
        function show(line) { // with the keyboard, the line one is on stays in sight
            const top = line.mapToItem(all, 0, 0).y
            if (top < contentY) contentY = Math.max(0, top - 20)
            else if (top + line.height > contentY + height) contentY = Math.min(contentHeight - height, top + line.height + 20 - height)
        }
        Column {
            id: all
            width: parent.width; spacing: 14
            Text { text: "Games"; color: "#ffffff"; font.pixelSize: 30 * root.big; font.weight: Font.DemiBold }
            Body { visible: text !== ""; text: root.info && root.info.graphics ? "Your graphics card: " + root.info.graphics : "" }
            App { app: "steam"; title: "Steam"; text: "Your Steam games, also those made for Windows. Volunteers at Flathub pack it for Linux, not Valve itself." }
            App { app: "heroic"; title: "Epic, GOG and Amazon games"; text: "With the app Heroic, packed by its own makers. Plays the games you own there." }
            Toggle {
                width: parent.width; big: root.big; on: root.info ? root.info.mode : true
                title: "Game mode"
                text: "While a game runs: full speed, no messages, no downloads, and the screen stays on."
                onToggled: on => root.choose("mode", on)
                onActiveFocusChanged: if (activeFocus) scroll.show(this)
            }
            Toggle {
                width: parent.width; big: root.big; on: root.info ? root.info.drives : false
                title: "Games on other drives"
                text: "Lets Steam and Heroic use the other drives in this PC. Close them first."
                onToggled: on => root.choose("drives", on)
                onActiveFocusChanged: if (activeFocus) scroll.show(this)
            }
        }
    }
    Text {
        anchors { left: parent.left; right: buttons.left; verticalCenter: buttons.verticalCenter; leftMargin: 40; rightMargin: 20 }
        text: root.problem || (root.info && root.info.room < 5 && (root.info.steam === "no" || root.info.heroic === "no") ? "Your drive is almost full: " + root.info.room + " GB free." : "")
        visible: text !== ""; color: "#ffb4ab"; font.pixelSize: 16 * root.big; wrapMode: Text.WordWrap
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        PushButton { big: root.big; text: "Close"; onClicked: root.done() }
    }
}
