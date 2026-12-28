// "Updates": where this PC stands, looking for updates now, and whether they come by themselves. Only what people see.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property real big: 1
    property string osName: ""
    property var info: null // {looked, word, looking, now, waiting, earlier, auto, news}, from /usr/libexec/myos/updates
    property bool asked: false // someone pressed "Look now" and it has not started yet
    property string problem
    signal look
    signal restart
    signal goBack
    signal automatic(bool on)
    signal done

    readonly property bool looking: asked || (info !== null && info.looking)
    readonly property bool ready: info !== null && info.waiting > 0
    function day(seconds) { return new Date(seconds * 1000).toLocaleDateString(Qt.locale(), Locale.LongFormat) }
    function moment(seconds) {
        const then = new Date(seconds * 1000), today = then.toDateString() === new Date().toDateString()
        return (today ? "" : then.toLocaleDateString(Qt.locale(), Locale.ShortFormat) + ", ") + then.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)
    }

    color: Shade.of("#0f0e1c")
    focus: true
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: root.done()

    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 16 * root.big; wrapMode: Text.WordWrap; lineHeight: 1.2; width: parent.width }
    component Head: Text { color: Shade.of("#ffffff"); font.pixelSize: 18 * root.big; font.weight: Font.DemiBold; wrapMode: Text.WordWrap; width: parent.width }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 14
            Text { text: L.t("Updates"); color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold }
            Rectangle {
                width: parent.width; height: Math.max(now.height, go.height) + 36; radius: 14; color: root.ready ? Shade.of("#2a2350") : Shade.of("#1b1930")
                visible: root.info !== null
                Column {
                    id: now
                    anchors { left: parent.left; right: go.left; leftMargin: 20; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Text {
                        color: Shade.of("#ffffff"); font.pixelSize: 21 * root.big; font.weight: Font.DemiBold; wrapMode: Text.WordWrap; width: parent.width
                        text: !root.info ? "" : root.ready ? L.t("A new version is ready") : root.looking ? L.t("Looking for updates...")
                            : ({ newest: L.t("Everything is up to date"), ready: L.t("Everything is up to date"), offline: L.t("No answer from the internet"), failed: L.t("The download did not work"), refused: L.t("An update was refused"),
                                 later: L.t("Updates are waiting"), off: L.t("Updates are switched off"), undone: L.t("The last update was undone"), back: L.t("You went back to this version") })[root.info.word] || L.t("Not looked yet")
                    }
                    Body {
                        text: !root.info ? "" : root.ready ? L.t("It is used at the next restart. Restarting takes as long as always.") : root.looking ? L.t("Apps and system. You can keep using the PC, and close this window.")
                            : ({ newest: L.t("Last looked: %1", root.moment(root.info.looked)), ready: L.t("Last looked: %1", root.moment(root.info.looked)), offline: L.t("Check your internet. It also tries again by itself."), failed: L.t("Nothing was changed. It also tries again by itself."),
                                 refused: L.t("It did not carry our signature, so it may come from someone else. Nothing was changed, and your PC keeps the version it has. It looks again by itself."),
                                 later: L.t("Someone was playing, or this connection has a data limit. Looking now gets them anyway."),
                                 off: L.t("Look now gets them once."),
                                 undone: L.t("It did not work on this PC. The next version comes by itself."), back: L.t("The next newer version comes by itself.") })[root.info.word] || L.t("It looks by itself a few minutes after the start.")
                    }
                    Body { visible: root.info !== null && root.info.now > 0; opacity: 0.8; font.pixelSize: 15 * root.big; text: root.info ? L.t("In use: %1, version of %2", root.osName, root.day(root.info.now)) : "" }
                }
                PushButton {
                    id: go
                    anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    big: root.big; strong: root.ready
                    text: root.ready ? L.t("Restart now") : L.t("Look now")
                    opacity: root.looking && !root.ready ? 0.4 : 1
                    onClicked: root.ready ? root.restart() : root.looking ? undefined : root.look()
                }
            }
            Toggle {
                width: parent.width; big: root.big; on: root.info ? root.info.auto : true
                title: L.t("Updates come by themselves")
                text: root.info && !root.info.auto ? L.t("Off. Old versions have known security holes, so look here at least once a month.") : L.t("Quietly, and never while you play. A new version is used at your next restart, it never restarts by itself.")
                onToggled: on => root.automatic(on)
            }
            Rectangle {
                width: parent.width; height: news.height + 36; radius: 14; color: Shade.of("#1b1930")
                visible: root.info !== null && root.info.news.length > 0
                Column {
                    id: news
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18; leftMargin: 20; rightMargin: 20 }
                    spacing: 6
                    Head { text: L.t("What changed lately") }
                    Repeater { model: root.info ? root.info.news : []; Body { required property string modelData; text: "•  " + L.t(modelData) } }
                }
            }
            Rectangle {
                width: parent.width; height: Math.max(before.height, back.height) + 28; radius: 14; color: Shade.of("#1b1930")
                visible: root.info !== null && root.info.earlier !== "none" && !root.ready
                Column {
                    id: before
                    anchors { left: parent.left; right: back.left; leftMargin: 20; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    spacing: 4
                    Head { text: root.info && root.info.earlier === "newer" ? L.t("The newer version is still here") : L.t("The version from before is still here") }
                    Body { text: L.t("Changing to it restarts the PC. Your files, apps and settings stay as they are.") }
                }
                PushButton { id: back; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } big: root.big; text: root.info && root.info.earlier === "newer" ? L.t("Use the newer one") : L.t("Go back"); onClicked: root.goBack() }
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
        PushButton { big: root.big; text: L.t("Close"); onClicked: root.done() }
    }
}
