// A line with a switch. The whole line can be clicked.
import QtQuick
import "shades.js" as Shade

Rectangle {
    id: line
    property string title
    property string text
    property bool on: false
    property real big: 1
    signal toggled(bool on)

    height: Math.max(words.height + 20, 44); radius: 12
    color: mouse.containsMouse || activeFocus ? Shade.of("#25223f") : "transparent"
    border.width: activeFocus ? 3 : 0; border.color: Shade.of("#ffffff")
    activeFocusOnTab: true
    Accessible.role: Accessible.CheckBox
    Accessible.name: title
    Accessible.description: text
    Accessible.checkable: true
    Accessible.checked: on
    Accessible.onPressAction: toggled(!on)
    Accessible.onToggleAction: toggled(!on)
    Keys.onSpacePressed: toggled(!on)
    Keys.onReturnPressed: toggled(!on)
    Keys.onEnterPressed: toggled(!on)
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: line.toggled(!line.on) }
    Column {
        id: words
        anchors { left: parent.left; right: track.left; leftMargin: 14; rightMargin: 20; verticalCenter: parent.verticalCenter }
        spacing: 2
        Text { text: line.title; color: Shade.of("#ffffff"); font.pixelSize: 17 * line.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
        Text { text: line.text; color: Shade.of("#c9c4dd"); font.pixelSize: 15 * line.big; width: parent.width; wrapMode: Text.WordWrap }
    }
    Rectangle {
        id: track
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: 52; height: 30; radius: 15; color: line.on ? Shade.of("#bba8ff") : "transparent"
        border.width: line.on ? 0 : 2; border.color: Shade.of("#8a85a3")
        Rectangle { width: line.on ? 22 : 16; height: width; radius: width / 2; anchors.verticalCenter: parent.verticalCenter; x: line.on ? 26 : 7; color: line.on ? Shade.of("#21124d") : Shade.of("#8a85a3") }
    }
}
