// "Graphics driver": NVIDIA's driver on a PC with Secure Boot, which wants to be asked first. Only what people see.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property real big: 1
    property var info: null // {state, card}, from /usr/libexec/myos/graphics-driver
    property string number // what the blue screen asks for. Only this window knows it
    property bool busy: false
    property string problem
    signal allow
    signal restart
    signal openPage(string page)
    signal done

    readonly property string is: info ? info.state : ""
    readonly property bool can: number === "" && (is === "key" || is === "waiting")
    onNumberChanged: Qt.callLater(() => root.forceActiveFocus())

    color: Shade.of("#0f0e1c")
    focus: true
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: root.done()

    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 17 * root.big; width: parent ? parent.width : 0; wrapMode: Text.WordWrap; lineHeight: 1.2 }
    component Head: Text { color: Shade.of("#ffffff"); font.pixelSize: 20 * root.big; font.weight: Font.DemiBold; width: parent ? parent.width : 0; wrapMode: Text.WordWrap }
    component Step: Row {
        id: step
        property string count
        property string text
        width: parent.width; spacing: 14
        Rectangle {
            width: 32 * root.big; height: width; radius: width / 2; color: Shade.of("#302c4f")
            Text { anchors.centerIn: parent; text: step.count; color: Shade.of("#ffffff"); font.pixelSize: 16 * root.big; font.weight: Font.DemiBold }
        }
        Body { width: parent.width - 32 * root.big - 14; text: step.text; topPadding: 4 * root.big }
    }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 16
            Text { text: L.t("Graphics driver"); color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold }
            Body { visible: text !== "" && root.number === ""; text: root.info && root.info.card ? L.t("Your graphics card: %1", root.info.card) : "" }
            Rectangle {
                width: parent.width; height: now.height + 40; radius: 14; color: Shade.of("#1b1930"); visible: root.info !== null && root.number === ""
                Column {
                    id: now
                    anchors { left: parent.left; right: parent.right; margins: 20; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    Head { text: ({
                        works: L.t("NVIDIA's own driver is running"), key: L.t("One more step for fast games"), waiting: L.t("The next restart asks for your number"),
                        update: L.t("The right driver comes with an update"), broken: L.t("NVIDIA's own driver does not start"), none: L.t("There is nothing to do here") })[root.is] || "" }
                    Body { text: ({
                        works: L.t("Games can use all of your graphics card."),
                        key: L.t("Your PC only starts drivers whose signature it knows (Secure Boot). It does not know the one of NVIDIA's driver yet, so a slower driver is used for now."),
                        waiting: L.t("Lost the number? Press the button to get a new one."),
                        update: L.t("Look for updates, then restart. Until then a slower driver is used."),
                        broken: L.t("A slower driver is used, so everything except games works as always."),
                        none: L.t("The driver for your graphics card is part of the system.") })[root.is] || "" }
                }
            }
            Column {
                width: parent.width; spacing: 14; visible: root.can
                Step { count: "1"; text: L.t("You type your password here and get a number with 4 digits.") }
                Step { count: "2"; text: L.t("The PC restarts and shows a blue screen. There you type the number.") }
                Step { count: "3"; text: L.t("That was it. You never have to do this again.") }
                Body { font.pixelSize: 15 * root.big; opacity: 0.8; text: L.t("From then on, your PC also accepts other drivers signed by Universal Blue, the project that prepares this one.") }
            }
            Rectangle {
                width: parent.width; height: code.height + 36; radius: 14; color: Shade.of("#2a2350"); visible: root.number !== ""
                Column {
                    id: code
                    anchors { left: parent.left; right: digits.left; leftMargin: 20; rightMargin: 20; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Head { text: L.t("This is your number") }
                    Body { text: L.t("Take a photo of this page with your phone, or write it down.") }
                }
                Text { id: digits; anchors { right: parent.right; rightMargin: 26; verticalCenter: parent.verticalCenter } text: root.number; color: Shade.of("#ffffff"); font.pixelSize: 48 * root.big; font.weight: Font.Bold; font.letterSpacing: 6 }
            }
            Column {
                width: parent.width; spacing: 14; visible: root.number !== ""
                Step { count: "1"; text: L.t("Press \"Restart now\" below. A blue screen in English appears. The mouse does not work there: use the arrow keys and Enter.") }
                Step { count: "2"; text: L.t("Three times the same: arrow down once, then Enter. That picks \"Enroll MOK\", \"Continue\" and \"Yes\".") }
                Step { count: "3"; text: L.t("Type the number and press Enter. You do not see what you type.") }
                Step { count: "4"; text: L.t("Pick \"Reboot\". The PC starts as always.") }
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
        PushButton { big: root.big; text: root.can || root.number !== "" ? L.t("Not now") : L.t("Close"); onClicked: root.done() }
        PushButton { big: root.big; strong: true; visible: root.can; enabled: !root.busy; text: root.is === "waiting" ? L.t("Get a new number") : L.t("Allow this driver"); onClicked: root.allow() }
        PushButton { big: root.big; strong: true; visible: root.number !== ""; text: L.t("Restart now"); onClicked: root.restart() }
        PushButton { big: root.big; strong: true; visible: root.is === "update"; text: L.t("Updates"); onClicked: root.openPage("updates") }
        PushButton { big: root.big; strong: true; visible: root.is === "broken"; text: L.t("Fix a problem"); onClicked: root.openPage("repair") }
    }
}
