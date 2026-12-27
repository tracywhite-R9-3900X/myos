// One choice: a moving picture, a name and a sentence. Works with the mouse, Tab, Space and Enter.
import QtQuick
import "shades.js" as Shade

Rectangle {
    id: card
    property string title
    property string text
    property bool arranged: false
    property bool chosen: false
    property bool moving: true
    property real big: 1
    property real most: 10000 // how high it may be. The words need their room, so the picture gets smaller
    signal picked

    implicitHeight: words.y + words.height + 22
    radius: 18
    color: mouse.containsMouse || activeFocus ? Shade.of("#25223f") : Shade.of("#1b1930")
    border.width: chosen || activeFocus ? 3 : 1
    border.color: chosen ? Shade.of("#bba8ff") : activeFocus ? Shade.of("#ffffff") : Shade.of("#3b3852")
    activeFocusOnTab: true
    Accessible.role: Accessible.RadioButton
    Accessible.name: title
    Accessible.description: text
    Accessible.checked: chosen
    Accessible.onPressAction: picked()
    Keys.onSpacePressed: picked()
    Keys.onReturnPressed: picked()
    Keys.onEnterPressed: picked()

    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { card.forceActiveFocus(); card.picked() } }

    // The picture: a small screen on which a second and a third window open.
    Rectangle {
        id: screen
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 18 }
        height: Math.max(44, Math.min(width * 0.56, card.most - words.height - 54))
        radius: 10; color: "#0f0d13"; clip: true
        property real step: 2 // 0: one window. 1: two. 2: three
        readonly property real gap: 8
        readonly property real second: Math.min(1, step)
        readonly property real third: Math.max(0, step - 1)
        SequentialAnimation on step {
            running: card.moving; loops: Animation.Infinite
            PropertyAction { value: 0 }
            PauseAnimation { duration: 900 }
            NumberAnimation { to: 1; duration: 450; easing.type: Easing.OutCubic }
            PauseAnimation { duration: 900 }
            NumberAnimation { to: 2; duration: 450; easing.type: Easing.OutCubic }
            PauseAnimation { duration: 2600 }
        }
        component Win: Rectangle {
            property color tint
            radius: 6; color: Qt.darker(tint, 1.9); border.width: 1; border.color: tint
            Rectangle { x: 1; y: 1; width: parent.width - 2; height: 11; radius: 5; color: parent.tint }
            Column {
                x: 9; y: 21; spacing: 6; width: parent.width - 18; visible: parent.width > 30
                Repeater { model: 3; Rectangle { width: parent.width * [0.9, 0.7, 0.8][index]; height: 5; radius: 2; color: "#55ffffff" } }
            }
        }
        // Side by side: windows keep their size, and the row scrolls to the newest one. That is what really happens.
        Item {
            anchors.fill: parent; anchors.margins: screen.gap; visible: card.arranged
            readonly property real unit: (width - screen.gap) / 2
            readonly property real scroll: screen.third * (unit + screen.gap)
            Win { tint: "#8fb7ff"; x: -parent.scroll; width: parent.unit; height: parent.height }
            Win { tint: "#bba8ff"; x: parent.unit + screen.gap - parent.scroll; width: parent.unit; height: parent.height; opacity: screen.second }
            Win { tint: "#9be0b4"; x: 2 * (parent.unit + screen.gap) - parent.scroll; width: parent.unit; height: parent.height; opacity: screen.third }
        }
        // Free: each new window opens on top of the others.
        Item {
            anchors.fill: parent; visible: !card.arranged
            Win { tint: "#8fb7ff"; x: parent.width * 0.07; y: parent.height * 0.09; width: parent.width * 0.52; height: parent.height * 0.58 }
            Win { tint: "#bba8ff"; x: parent.width * 0.25; y: parent.height * 0.21; width: parent.width * 0.52; height: parent.height * 0.58; opacity: screen.second; scale: 0.8 + 0.2 * screen.second }
            Win { tint: "#9be0b4"; x: parent.width * 0.43; y: parent.height * 0.34; width: parent.width * 0.5; height: parent.height * 0.56; opacity: screen.third; scale: 0.8 + 0.2 * screen.third }
        }
    }
    Column {
        id: words
        anchors { top: screen.bottom; left: parent.left; right: parent.right; margins: 18; topMargin: 14 }
        spacing: 6
        Text { text: card.title; color: Shade.of("#ffffff"); font.pixelSize: 21 * card.big; font.weight: Font.DemiBold }
        Text { text: card.text; color: Shade.of("#c9c4dd"); font.pixelSize: 15 * card.big; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.15 }
    }
}
