// The pages of the welcome window. Only what people see: shell.qml does what they choose.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property string osName: "this PC"
    property string style // "floating", "tiling" or nothing yet
    property var screens: [] // [{name, label, now, options: [{mode, hz, size}]}], only screens that can go faster.
                             // "size" is only there when the picture would become less sharp.
    property string problem // what went wrong, in plain words
    property int seconds: 0 // left before the screen goes back by itself. 0: not trying anything
    property bool appsComing: false
    property bool moving: true
    property int page: 0 // 0: windows. 1: screen speed. 2: good to know. 3: easier to see and use
    property var easier: ({ text: 1, contrast: false, calm: false, keyboard: false, reader: false })
    property bool onlyEasier: false // opened for that page alone
    readonly property real big: 1 + (easier.text - 1) * 0.6 // these pages have large text already
    readonly property var screen: screens.length > 0 ? screens[0] : null
    readonly property var order: screens.length > 0 || page === 1 ? [0, 1, 2] : [0, 2]
    signal pickStyle(string style)
    signal tryScreen(var screen, var option)
    signal keepScreen
    signal undoScreen
    signal skipScreen
    signal done
    signal setEasier(string what, string value)
    signal bringFiles

    color: Shade.of("#0f0e1c")
    focus: true
    function next() { page = order[Math.min(order.indexOf(page) + 1, order.length - 1)] }
    // No frame around anything until someone uses the keyboard: it would look like a choice we made for them.
    onPageChanged: { problem = ""; root.forceActiveFocus() }
    Keys.onPressed: event => {
        if (!root.activeFocus) { Keyboard.step(root, root.Window.activeFocusItem, event); return }
        if (![Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) return
        (page === 0 ? free : page === 1 && screen !== null ? tries.itemAt(0) : page === 3 ? sizes.itemAt(0) : onward).forceActiveFocus()
        event.accepted = true
    }
    // The buttons change places here, so never leave the keyboard on one that is gone.
    onSecondsChanged: if (seconds === 0) root.forceActiveFocus(); else if (!keep.activeFocus && !back.activeFocus) back.forceActiveFocus()
    onScreensChanged: if (page === 1) root.forceActiveFocus()

    component Title: Text { color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 17 * root.big; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2 }

    // 1. How windows behave
    Item {
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: ways.top; margins: 40; bottomMargin: 16 }
        visible: root.page === 0
        Column {
            id: head
            width: parent.width; spacing: 8
            Title { text: L.t("Welcome to %1. How should windows open?", root.osName) }
            Body { text: L.t("Pick what feels right. Nothing breaks, and you can change it any time.") }
        }
        Row {
            id: cards
            anchors { top: head.bottom; topMargin: 26; left: parent.left; right: parent.right; bottom: parent.bottom }
            spacing: 24
            Card {
                big: root.big
                id: free
                width: (parent.width - 24) / 2; most: cards.height
                title: L.t("Freely"); text: L.t("On top of each other, and you drag them where you want. Like Windows and Mac.")
                chosen: root.style === "floating"; moving: root.moving && root.page === 0; onPicked: root.pickStyle("floating")
                KeyNavigation.right: side
            }
            Card {
                big: root.big
                id: side
                width: (parent.width - 24) / 2; most: cards.height
                arranged: true
                title: L.t("Side by side"); text: L.t("In a row, never covering each other. More than fit? The row scrolls. Quick with the keyboard.")
                chosen: root.style === "tiling"; moving: root.moving && root.page === 0; onPicked: root.pickStyle("tiling")
                KeyNavigation.left: free
            }
        }
    }

    // 2. The speed of the screen
    LongPage {
        id: speed
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: ways.top; margins: 40; rightMargin: 26; bottomMargin: 12 }
        visible: root.page === 1
        Column {
            width: speed.room; spacing: 18
            Title { text: root.seconds > 0 ? L.t("Does the picture look good?") : root.screen ? L.t("Your screen can be smoother") : L.t("Your screen is at its best speed") }
            Body {
                text: root.seconds > 0 ? L.t("If you do nothing, it goes back by itself in %1 seconds.", root.seconds)
                    : root.screen ? (root.screen.label ? root.screen.label + ": " : "") + L.t("%1 pictures a second now, and it can show more. The screen may go black for a moment. If it stays black, just wait: it comes back by itself.", root.screen.now)
                    : L.t("Movement and games look as smooth as this screen allows.")
            }
            Body {
                visible: root.seconds === 0 && root.screen !== null && root.screen.options.some(o => o.size)
                text: L.t("A smaller picture size is less sharp, but it can be the better one for games.")
            }
            Item { width: 1; height: 6 }
            Row {
                spacing: 14; visible: root.seconds === 0 && root.screen !== null
                Repeater {
                    id: tries
                    model: root.screen ? root.screen.options : []
                    PushButton {
                        big: root.big
                        required property var modelData
                        text: modelData.size ? L.t("Try %1 Hz at %2", modelData.hz, modelData.size) : L.t("Try %1 Hz", modelData.hz); strong: true
                        onClicked: root.tryScreen(root.screen, modelData)
                    }
                }
                PushButton { big: root.big; text: L.t("Leave it"); onClicked: root.skipScreen() }
            }
            Row {
                spacing: 14; visible: root.seconds > 0
                PushButton { big: root.big; id: keep; text: L.t("Yes, keep it"); strong: true; onClicked: root.keepScreen() }
                PushButton { big: root.big; id: back; text: L.t("No, go back"); onClicked: root.undoScreen() }
            }
        }
    }

    // 3. Good to know
    LongPage {
        id: good
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: ways.top; margins: 40; rightMargin: 26; bottomMargin: 12 }
        visible: root.page === 2
        Column {
            width: good.room; spacing: 22
            Title { text: L.t("That's all. Good to know:") }
            Repeater {
                model: [[L.t("Windows key"), L.t("Press it to find and open anything.")],
                    [L.t("The mouse"), L.t("The menu is at the top left. The bottom left corner shows all windows.")],
                    [L.t("Windows key + F1"), L.t("Shows all shortcuts. Everything also works with the mouse.")],
                    [L.t("Updates"), L.t("Come by themselves and are used at the next restart. A bad one is undone.")],
                    [L.t("Apps"), root.appsComing ? L.t("Firefox and the app store are being installed now. Give it a few minutes.") : L.t("Get more in the app store. It is called Bazaar.")]]
                Row {
                    required property var modelData
                    spacing: 20; width: parent.width
                    Text { text: parent.modelData[0]; color: Shade.of("#bba8ff"); font.pixelSize: 17 * root.big; font.weight: Font.DemiBold; width: 180; wrapMode: Text.WordWrap }
                    Text { text: parent.modelData[1]; color: Shade.of("#e7e3f5"); font.pixelSize: 17 * root.big; width: parent.width - 200; wrapMode: Text.WordWrap }
                }
            }
            Body { text: L.t("Want to see this again? Search for \"Welcome\"."); font.pixelSize: 15 * root.big }
        }
    }

    // Easier to see and use
    LongPage {
        id: help
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: ways.top; margins: 40; rightMargin: 26; topMargin: 32; bottomMargin: 12 }
        visible: root.page === 3
        Column {
            width: help.room; spacing: 4
            Title { text: L.t("Easier to see and use") }
            Item { width: 1; height: 8 }
            Row {
                spacing: 12; leftPadding: 14; bottomPadding: 6
                Text { text: L.t("Text size"); color: Shade.of("#ffffff"); font.pixelSize: 17 * root.big; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter; rightPadding: 12 }
                Repeater {
                    id: sizes
                    model: [[L.t("Normal"), 1], [L.t("Bigger"), 1.25], [L.t("Biggest"), 1.5]]
                    PushButton {
                        required property var modelData
                        big: root.big
                        text: modelData[0]; strong: root.easier.text === modelData[1]
                        Accessible.role: Accessible.RadioButton; Accessible.name: L.t("Text size") + ": " + text; Accessible.checkable: true; Accessible.checked: strong
                        onClicked: root.setEasier("text", modelData[1])
                    }
                }
            }
            Repeater {
                model: [["contrast", L.t("Clearer contrast"), L.t("Stronger lines and colours in apps.")],
                    ["calm", L.t("Less movement"), L.t("Windows and menus appear without gliding.")],
                    ["keyboard", L.t("Keyboard on the screen"), L.t("Opens when you click a text field. Or press Windows key + Ctrl + O.")],
                    ["reader", L.t("Read the screen aloud"), L.t("Not finished: some apps and parts of the desktop stay silent. Windows key + Ctrl + Enter.")]]
                Toggle {
                    required property var modelData
                    width: parent.width; big: root.big
                    title: modelData[1]; text: modelData[2]; on: root.easier[modelData[0]] === true
                    onToggled: on => root.setEasier(modelData[0], on ? "on" : "off")
                }
            }
        }
    }

    Text {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 40; rightMargin: 40; bottomMargin: 92 }
        text: root.problem; visible: text !== ""; color: Shade.of("#ffb4ab"); font.pixelSize: 16 * root.big; wrapMode: Text.WordWrap
    }

    // The way on
    Row {
        id: ways
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        spacing: 14
        PushButton { big: root.big; text: L.t("Easier to see and use"); visible: root.page === 0; onClicked: root.page = 3 }
        PushButton { big: root.big; text: L.t("Bring my files over"); visible: root.page === 2; onClicked: root.bringFiles() }
        PushButton {
            id: onward
            big: root.big
            visible: root.page !== 1 || root.screen === null
            text: root.page === 3 ? (root.onlyEasier ? L.t("Done") : L.t("Back")) : root.page === 2 ? L.t("Start") : root.page === 0 && root.style === "" ? L.t("Decide later") : L.t("Next")
            strong: root.page !== 0 || root.style !== ""
            onClicked: root.page === 2 || root.onlyEasier ? root.done() : root.page === 3 ? root.page = 0 : root.next()
        }
    }
    Row {
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 40; bottomMargin: 50 }
        spacing: 8; visible: root.page !== 3
        Repeater { model: root.order; Rectangle { required property int modelData; width: modelData === root.page ? 22 : 8; height: 8; radius: 4; color: modelData === root.page ? Shade.of("#bba8ff") : Shade.of("#3b3852") } }
    }
}
