// "Make room": what fills the drive, and a button for each. Only what people see: RoomShell.qml does the work.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property var info: null // {size, free, whole, rows: [{what, size, names}], files: [{path, name, folder, size, changed}]}
    property string busy // what is being done, or the path of a file
    property string sure // what was pressed once and cannot be taken back
    property string problem
    property bool deleted: false // something went into the bin just now
    property real big: 1
    signal act(string what)
    signal remove(string path)
    signal show(string path)
    signal done

    color: Shade.of("#0f0e1c")
    focus: true
    onInfoChanged: root.forceActiveFocus() // the lines are new ones, and the keyboard was on an old one
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: root.done()
    function line(text) { return text.charAt(0).toUpperCase() + text.slice(1) } // "less than 1 MB" can come first
    function size(bytes) {
        if (bytes >= 1e9) return (bytes / 1e9).toLocaleString(Qt.locale(), "f", bytes >= 1e10 ? 0 : 1) + " GB"
        return bytes >= 1e6 ? Math.round(bytes / 1e6) + " MB" : L.t("less than 1 MB")
    }
    function list(names) { return names.map(n => n.name + (n.size ? " (" + size(n.size) + ")" : "")).join(", ") }
    readonly property var kinds: ({
        bin: { title: L.t("The bin"), button: L.t("Empty it"), again: L.t("Empty it for good"), text: L.t("What you deleted is still here.") },
        downloads: { title: L.t("Downloads"), button: L.t("Open"), text: L.t("Old setup files and archives pile up here.") },
        leftovers: { title: L.t("Copies that apps keep to be faster"), button: L.t("Clean up"), text: L.t("They come back by themselves when an app needs them.") },
        windows: { title: L.t("Windows programs"), button: "", text: L.t("The programs and everything they saved.") },
        steam: { title: L.t("Games in Steam"), button: L.t("Open Steam"), text: L.t("To remove one there: right-click it, then Manage, then Uninstall.") },
        heroic: { title: L.t("Games in Heroic"), button: L.t("Open Heroic"), text: L.t("To remove one there: click it, then the three dots, then Uninstall.") },
        apps: { title: L.t("Apps"), button: L.t("Open the app store"), text: L.t("You can remove the ones you do not use there.") }
    })

    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 15 * root.big; wrapMode: Text.Wrap; lineHeight: 1.2; textFormat: Text.PlainText }
    component Head: Text { color: Shade.of("#ffffff"); font.pixelSize: 18 * root.big; font.weight: Font.DemiBold; wrapMode: Text.Wrap; textFormat: Text.PlainText }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 12
            Text { text: L.t("Make room"); color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold }
            Rectangle {
                width: parent.width; height: drive.height + 32; radius: 14; color: Shade.of("#1b1930")
                Column {
                    id: drive
                    readonly property real used: root.info ? 1 - root.info.free / root.info.size : 0
                    anchors { left: parent.left; right: parent.right; margins: 18; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    Head { width: parent.width; text: root.info ? root.line(L.t("%1 free of %2", root.size(root.info.free), root.size(root.info.size))) : L.t("Looking at what fills your drive...") }
                    Rectangle {
                        width: parent.width; height: 10; radius: 5; color: Shade.of("#3b3852")
                        Rectangle { width: Math.max(10, parent.width * drive.used); visible: root.info !== null; height: 10; radius: 5; color: drive.used > 0.9 ? Shade.of("#ffb4ab") : Shade.of("#bba8ff") }
                    }
                    Body { width: parent.width; visible: text !== ""; text: !root.info ? L.t("This takes a few seconds, on an old drive a minute.") : root.deleted ? L.t("It is in the bin. Empty the bin to get the room.") : !root.info.whole ? L.t("There are very many files here, so this is only a part of them.") : "" }
                }
            }
            Repeater {
                model: root.info ? root.info.rows : []
                Rectangle {
                    id: row
                    required property var modelData
                    readonly property string what: modelData.what
                    readonly property var kind: root.kinds[what]
                    readonly property bool asked: root.sure === what
                    width: parent.width; height: Math.max(words.height, push.height) + 26; radius: 14; color: Shade.of("#1b1930")
                    Column {
                        id: words
                        anchors { left: parent.left; right: amount.left; leftMargin: 18; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 3
                        Head { width: parent.width; text: row.kind.title }
                        Body { width: parent.width; visible: text !== ""; text: root.list(row.modelData.names); maximumLineCount: 2; elide: Text.ElideRight }
                        Body { width: parent.width; text: row.asked ? L.t("Nobody can bring it back then.") : row.kind.text; color: row.asked ? Shade.of("#ffb4ab") : Shade.of("#a7a2bd") }
                    }
                    Head { id: amount; anchors { right: push.visible ? push.left : parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } text: root.size(row.modelData.size); wrapMode: Text.NoWrap }
                    PushButton {
                        id: push
                        visible: row.kind.button !== ""
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        big: root.big; strong: row.asked
                        text: root.busy === row.what ? L.t("Working on it...") : row.asked ? row.kind.again : row.kind.button
                        Accessible.name: text + ": " + row.kind.title
                        opacity: root.busy === "" ? 1 : 0.4
                        onClicked: if (root.busy === "") { if (row.kind.again && !row.asked) root.sure = row.what; else root.act(row.what) }
                    }
                }
            }
            Head { visible: root.info !== null && root.info.files.length > 0; topPadding: 10; text: L.t("Your biggest files"); font.pixelSize: 21 * root.big }
            Repeater {
                model: root.info ? root.info.files : []
                Rectangle {
                    id: file
                    required property var modelData
                    width: parent.width; height: Math.max(about.height, remove.height) + 22; radius: 14; color: Shade.of("#1b1930")
                    Column {
                        id: about
                        anchors { left: parent.left; right: show.left; leftMargin: 18; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 3
                        Head { width: parent.width; text: file.modelData.name; font.pixelSize: 17 * root.big; wrapMode: Text.NoWrap; elide: Text.ElideMiddle }
                        Body { width: parent.width; elide: Text.ElideMiddle; wrapMode: Text.NoWrap; text: [root.size(file.modelData.size), new Date(file.modelData.changed * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat), file.modelData.folder === "." ? "" : file.modelData.folder].filter(t => t).join("   ") }
                    }
                    PushButton { id: show; anchors { right: remove.left; rightMargin: 10; verticalCenter: parent.verticalCenter } big: root.big * 0.9; text: L.t("Show"); Accessible.name: text + ": " + file.modelData.name; onClicked: root.show(file.modelData.path) }
                    PushButton { id: remove; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } big: root.big * 0.9; text: L.t("To the bin"); Accessible.name: text + ": " + file.modelData.name; opacity: root.busy === "" ? 1 : 0.4; onClicked: if (root.busy === "") root.remove(file.modelData.path) }
                }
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
