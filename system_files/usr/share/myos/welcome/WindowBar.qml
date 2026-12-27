// The top of our windows, like in Settings: no bar in another colour, only the two buttons. Hold the top to move the window,
// hold an edge to change its size. The keyboard passes by: every page has its own way to close, and Escape.
import QtQuick
import "words.js" as L
import "shades.js" as Shade

Item {
    id: root
    required property var target // the window
    property real big: 1
    signal close
    anchors.fill: parent; z: 10

    component Corner: Rectangle {
        id: button
        property string name
        property Component sign
        signal clicked
        width: 30 * root.big; height: width; radius: width / 2
        color: mouse.pressed ? Shade.of("#403b66") : mouse.containsMouse ? Shade.of("#302c4f") : "transparent"
        Accessible.role: Accessible.Button; Accessible.name: name; Accessible.onPressAction: clicked()
        Loader { anchors.centerIn: parent; sourceComponent: button.sign }
        MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; onClicked: button.clicked() }
    }

    MouseArea {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 38
        onPressed: root.target.startSystemMove()
        onDoubleClicked: root.target.maximized = !root.target.maximized
    }
    Repeater {
        model: [
            { edges: Qt.TopEdge, shape: Qt.SizeVerCursor }, { edges: Qt.BottomEdge, shape: Qt.SizeVerCursor },
            { edges: Qt.LeftEdge, shape: Qt.SizeHorCursor }, { edges: Qt.RightEdge, shape: Qt.SizeHorCursor },
            { edges: Qt.TopEdge | Qt.LeftEdge, shape: Qt.SizeFDiagCursor }, { edges: Qt.TopEdge | Qt.RightEdge, shape: Qt.SizeBDiagCursor },
            { edges: Qt.BottomEdge | Qt.LeftEdge, shape: Qt.SizeBDiagCursor }, { edges: Qt.BottomEdge | Qt.RightEdge, shape: Qt.SizeFDiagCursor }
        ]
        MouseArea {
            required property var modelData
            readonly property bool sides: modelData.edges & (Qt.LeftEdge | Qt.RightEdge)
            readonly property bool ends: modelData.edges & (Qt.TopEdge | Qt.BottomEdge)
            width: sides ? (ends ? 12 : 6) : root.width; height: ends ? (sides ? 12 : 6) : root.height
            x: modelData.edges & Qt.RightEdge ? root.width - width : 0; y: modelData.edges & Qt.BottomEdge ? root.height - height : 0
            cursorShape: modelData.shape
            onPressed: root.target.startSystemResize(modelData.edges)
        }
    }
    Row {
        anchors { right: parent.right; top: parent.top; margins: 8 }
        spacing: 4
        Corner {
            name: L.t("Full size")
            sign: Rectangle { width: 11 * root.big; height: width; radius: 2; color: "transparent"; border.width: 1.5; border.color: Shade.of("#c9c4dd") }
            onClicked: root.target.maximized = !root.target.maximized
        }
        Corner {
            name: L.t("Close")
            sign: Item {
                width: 14 * root.big; height: width
                Repeater { model: [45, -45]; Rectangle { required property int modelData; anchors.centerIn: parent; width: parent.width; height: 1.6; radius: 0.8; rotation: modelData; color: Shade.of("#c9c4dd"); antialiasing: true } }
            }
            onClicked: root.close()
        }
    }
}
