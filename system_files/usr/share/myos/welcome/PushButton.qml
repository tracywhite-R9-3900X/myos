import QtQuick

Rectangle {
    id: button
    property string text
    property bool strong: false
    property real big: 1
    signal clicked

    implicitWidth: label.implicitWidth + 44; implicitHeight: 46 * big
    radius: height / 2; opacity: enabled ? 1 : 0.4
    color: strong ? (mouse.containsMouse ? "#e0d2ff" : "#d0bcff") : (mouse.containsMouse ? "#36333d" : "transparent")
    border.width: activeFocus ? 3 : strong ? 0 : 1
    border.color: activeFocus ? "#ffffff" : "#79747e"
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    Text { id: label; anchors.centerIn: parent; text: button.text; color: button.strong ? "#381e72" : "#e6e0e9"; font.pixelSize: 16 * button.big; font.weight: Font.Medium }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; enabled: button.enabled; cursorShape: Qt.PointingHandCursor; onClicked: button.clicked() }
}
