// "Games": the apps for games with one click each, and what happens while one runs. Only what people see.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property var info: null // {steam, heroic: "no" | "coming" | "yes", mode, drives, fps, driver, graphics, room, windows: [{device, name, size, open, games, used}]}
    property string problem
    property real big: 1
    signal install(string app)
    signal open(string app)
    signal choose(string what, bool on)
    signal openDrive(string device)
    signal openPage(string page)
    property string opening // this drive, right now
    property bool fpsComing // the part that shows it is being downloaded
    // A button that was just used can be gone. The keyboard must not hang in the air then.
    onInfoChanged: Qt.callLater(() => { const now = root.Window.activeFocusItem; if (!now || !now.visible) root.forceActiveFocus() })
    signal done

    color: Shade.of("#0f0e1c")
    focus: true
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: root.done()

    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 17 * root.big; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2 }
    component Line: Rectangle {
        id: line
        property string title
        property string text
        property alias button: button
        signal clicked
        width: parent.width; height: Math.max(words.height, button.height) + 28; radius: 14; color: Shade.of("#1b1930")
        Column {
            id: words
            anchors { left: parent.left; right: button.visible ? button.left : parent.right; leftMargin: 18; rightMargin: 18; verticalCenter: parent.verticalCenter }
            spacing: 4
            Text { text: line.title; color: Shade.of("#ffffff"); font.pixelSize: 18 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
            Body { text: line.text; font.pixelSize: 16 * root.big }
        }
        PushButton {
            id: button
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            big: root.big
            Accessible.name: text + " " + line.title
            onClicked: line.clicked()
        }
    }
    component App: Line {
        property string app
        property string about
        readonly property string is: root.info ? root.info[app] : ""
        text: is === "coming" ? L.t("It is being installed. You can close this window, a message tells you when it is ready.") : about
        button.strong: is === "no" && app === "steam"
        button.text: is === "yes" ? L.t("Open") : is === "coming" ? L.t("Installing...") : L.t("Install")
        button.enabled: is === "yes" || is === "no"
        onClicked: is === "yes" ? root.open(app) : root.install(app)
    }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 14
            Text { text: L.t("Games"); color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold }
            Body { visible: text !== ""; text: root.info && root.info.graphics ? L.t("Your graphics card: %1", root.info.graphics) : "" }
            Line {
                visible: root.info !== null && (root.info.driver === "key" || root.info.driver === "waiting")
                title: L.t("One more step for fast games"); text: L.t("It takes two minutes.")
                button.text: L.t("Show"); button.strong: true
                onClicked: root.openPage("driver")
            }
            App { app: "steam"; title: "Steam"; about: L.t("Your Steam games, also those made for Windows. Volunteers at Flathub pack it for Linux, not Valve itself.") }
            App { app: "heroic"; title: L.t("Epic, GOG and Amazon games"); about: L.t("With the app Heroic, packed by its own makers. Plays the games you own there.") }
            Toggle {
                width: parent.width; big: root.big; on: root.info ? root.info.mode : true
                title: L.t("Game mode")
                text: L.t("While a game runs: full speed, no messages, no downloads, and the screen stays on.")
                onToggled: on => root.choose("mode", on)
            }
            Toggle {
                visible: root.info !== null && (root.info.steam === "yes" || root.info.heroic === "yes")
                width: parent.width; big: root.big; on: root.info ? root.info.fps : false
                title: L.t("Show FPS in games")
                text: root.fpsComing ? L.t("One moment...") : L.t("In the corner: frames per second, load and temperature. From the next time Steam or Heroic starts. The right Shift key + F12 hides it. Some older games do not show it.")
                onToggled: on => { if (!root.fpsComing) root.choose("fps", on) }
            }
            Toggle {
                width: parent.width; big: root.big; on: root.info ? root.info.drives : false
                title: L.t("Games on other drives")
                text: L.t("Lets Steam and Heroic use the other drives in this PC, also those from Windows. Close them first.")
                onToggled: on => root.choose("drives", on)
            }
            // The games that Windows installed are often on a drive of their own. Steam only sees it when it is open.
            Repeater {
                model: root.info && root.info.steam === "yes" && root.info.drives ? root.info.windows || [] : []
                Line {
                    id: drive
                    required property var modelData
                    title: L.t("Drive from Windows: %1", (modelData.name || "?") + ", " + L.size(modelData.size * 1e9))
                    text: root.opening === modelData.device ? L.t("One moment...")
                        : !modelData.open ? L.t("Are your Steam games on it? Open it to see.")
                        : modelData.used ? L.t("Steam uses this drive. It opens by itself from now on.")
                        : modelData.games > 0 ? L.t("Steam games: %1. To play them here, open Settings in Steam, then Storage, and add this drive. It works, but slower than from the drive of this system, and Valve does not recommend it.", modelData.games)
                        : L.t("There are no Steam games on it.")
                    button.visible: !modelData.open
                    button.text: L.t("Open")
                    onClicked: root.openDrive(modelData.device)
                }
            }
        }
    }
    Text {
        anchors { left: parent.left; right: buttons.left; verticalCenter: buttons.verticalCenter; leftMargin: 40; rightMargin: 20 }
        text: root.problem || (root.info && root.info.room < 5 && (root.info.steam === "no" || root.info.heroic === "no") ? L.t("Your drive is almost full: %1 GB free.", root.info.room) : "")
        visible: text !== ""; color: Shade.of("#ffb4ab"); font.pixelSize: 16 * root.big; wrapMode: Text.WordWrap
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        PushButton { big: root.big; text: L.t("Close"); onClicked: root.done() }
    }
}
