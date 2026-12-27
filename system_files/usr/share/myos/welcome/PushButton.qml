import QtQuick
import "shades.js" as Shade

Rectangle {
    id: button
    property string text
    property bool strong: false
    property real big: 1
    signal clicked

    implicitWidth: label.implicitWidth + 44; implicitHeight: 46 * big
    radius: height / 2; opacity: enabled ? 1 : 0.4
    color: strong ? (mouse.containsMouse ? Shade.of("#d2c4ff") : Shade.of("#bba8ff")) : (mouse.containsMouse ? Shade.of("#302c4f") : "transparent")
    border.width: activeFocus ? 3 : strong ? 0 : 1
    border.color: activeFocus ? Shade.of("#ffffff") : Shade.of("#8a85a3")
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Text { id: label; anchors.centerIn: parent; text: button.text; color: button.strong ? Shade.of("#21124d") : Shade.of("#e7e3f5"); font.pixelSize: 16 * button.big; font.weight: Font.Medium }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; enabled: button.enabled; cursorShape: Qt.PointingHandCursor; onClicked: button.clicked() }
}
