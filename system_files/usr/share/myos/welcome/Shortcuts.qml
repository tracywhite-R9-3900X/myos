// All shortcuts, with the names that are on the keys. Only what people see: ShortcutsShell.qml reads them.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property var groups: [] // [{title, keys: [{keys: ["Mod", "E"], title}]}]
    property real big: 1
    signal done

    readonly property var headings: ({ "Find and open": L.t("Find and open"), "Windows and desktops": L.t("Windows and desktops"), "Help": L.t("When you need help"), "Your own": L.t("Your own") })
    readonly property var names: ({ Mod: "Windows", Super: "Windows", XF86Launch9: "Windows", Shift: L.t("Shift"), Ctrl: L.t("Ctrl"), Delete: L.t("Del"), Print: L.t("Print Screen"), Space: L.t("Space"), Return: "Enter", Escape: "Esc",
        Left: "←", Right: "→", Up: "↑", Down: "↓", Period: ".", Comma: ",", Semicolon: ";", Slash: "/", Minus: "-", Equal: "=", Plus: "+", BackSpace: "⌫", Page_Up: "PgUp", Page_Down: "PgDn",
        WheelScrollDown: L.t("Mouse wheel"), WheelScrollUp: L.t("Mouse wheel") })
    function name(key) { return names[key] || key.replace(/^XF86/, "") }

    color: Shade.of("#0f0e1c")
    focus: true
    Keys.onPressed: event => { if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) { scroll.step(event.key === Qt.Key_Down); event.accepted = true } else Keyboard.step(root, root.Window.activeFocusItem, event) }
    Keys.onEscapePressed: root.done()

    component Group: Column {
        id: group
        property var what: null
        property real widest: 130 * root.big // so all texts start at the same place
        visible: what !== null && what !== undefined
        spacing: 7
        Text { text: group.what ? root.headings[group.what.title] || group.what.title : ""; color: Shade.of("#bba8ff"); font.pixelSize: 17 * root.big; font.weight: Font.DemiBold; bottomPadding: 3 }
        Repeater {
            model: group.what ? group.what.keys : []
            Item {
                id: line
                required property var modelData
                width: group.width; height: Math.max(caps.height, says.height)
                Accessible.role: Accessible.StaticText; Accessible.name: modelData.keys.map(root.name).join(" + ") + ": " + L.t(modelData.title)
                Row {
                    id: caps
                    spacing: 5; anchors.verticalCenter: parent.verticalCenter
                    onWidthChanged: group.widest = Math.max(group.widest, width)
                    Repeater {
                        model: line.modelData.keys
                        Rectangle {
                            required property string modelData
                            width: Math.max(height, cap.implicitWidth + 16); height: 27 * root.big; radius: 7; color: Shade.of("#25223f"); border.width: 1; border.color: Shade.of("#57527a")
                            Text { id: cap; anchors.centerIn: parent; text: root.name(parent.modelData); color: Shade.of("#ffffff"); font.pixelSize: 13.5 * root.big; font.weight: Font.Medium }
                        }
                    }
                }
                Text {
                    id: says
                    anchors { left: parent.left; leftMargin: group.widest + 14; right: parent.right; verticalCenter: parent.verticalCenter }
                    text: L.t(line.modelData.title); color: Shade.of("#dcd7ec"); font.pixelSize: 15 * root.big; wrapMode: Text.WordWrap; textFormat: Text.PlainText
                }
            }
        }
    }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 12 }
        Column {
            width: scroll.room; spacing: 18
            Column {
                width: parent.width; spacing: 6
                Text { text: L.t("Shortcuts"); color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold }
                Text { text: L.t("Handy, but never needed: everything also works with the mouse."); color: Shade.of("#c9c4dd"); font.pixelSize: 16 * root.big; width: parent.width; wrapMode: Text.WordWrap }
            }
            Flow {
                id: both
                readonly property bool wide: width > 780 * root.big
                width: parent.width; spacing: 28
                Group { width: both.wide ? (both.width - 28) * 0.45 : both.width; what: root.groups[0] || null }
                Group { width: both.wide ? (both.width - 28) * 0.55 - 1 : both.width; what: root.groups[1] || null }
                Group { width: both.wide ? (both.width - 28) * 0.45 : both.width; what: root.groups[2] || null }
                Group { width: both.wide ? (both.width - 28) * 0.55 - 1 : both.width; what: root.groups[3] || null }
            }
        }
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        PushButton { big: root.big; text: L.t("Close"); onClicked: root.done() }
    }
}
