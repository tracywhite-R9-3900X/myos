// A line with a slider. "moved" while it moves, "picked" when it stands still.
import QtQuick
import "shades.js" as Shade

Rectangle {
    id: line
    property string title
    property string text
    property string shown: String(value)
    property real value: 0
    property real from: 0
    property real to: 10
    property real step: 1
    property real big: 1
    readonly property bool moving: mouse.pressed || later.running
    signal moved(real value)
    signal picked(real value)

    function move(to_) {
        const next = Math.max(from, Math.min(to, Math.round((to_ - from) / step) * step + from))
        if (next !== value) moved(next)
        later.restart()
    }
    Timer { id: later; interval: 250; onTriggered: if (mouse.pressed) restart(); else line.picked(line.value) }

    height: Math.max(words.height + 18, 44); radius: 12
    color: mouse.containsMouse || mouse.pressed || activeFocus ? Shade.of("#25223f") : "transparent"
    border.width: activeFocus ? 3 : 0; border.color: Shade.of("#ffffff")
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.name: title + ", " + shown
    Accessible.description: text
    Accessible.onIncreaseAction: move(value + step)
    Accessible.onDecreaseAction: move(value - step)
    Keys.onRightPressed: move(value + step)
    Keys.onLeftPressed: move(value - step)
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Home) move(from)
        else if (event.key === Qt.Key_End) move(to)
        else return
        event.accepted = true
    }
    Column {
        id: words
        anchors { left: parent.left; right: track.left; leftMargin: 14; rightMargin: 20; verticalCenter: parent.verticalCenter }
        spacing: 2
        Text { text: line.title; color: Shade.of("#ffffff"); font.pixelSize: 17 * line.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
        Text { visible: text !== ""; text: line.text; color: Shade.of("#c9c4dd"); font.pixelSize: 15 * line.big; width: parent.width; wrapMode: Text.WordWrap }
    }
    Item {
        id: track
        anchors { right: number.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: Math.max(150, line.width * 0.36); height: 44
        readonly property real at: line.to > line.from ? (line.value - line.from) / (line.to - line.from) : 0
        Rectangle { anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter } height: 6; radius: 3; color: Shade.of("#3b3852") }
        Rectangle { anchors { left: parent.left; verticalCenter: parent.verticalCenter } width: knob.x + knob.width / 2; height: 6; radius: 3; color: Shade.of("#bba8ff") }
        Rectangle { id: knob; x: track.at * (track.width - width); anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: 11; color: mouse.pressed ? Shade.of("#ffffff") : Shade.of("#d2c4ff") }
        MouseArea {
            id: mouse
            anchors { fill: parent; leftMargin: -8; rightMargin: -8 }
            hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
            function go(x) { line.move(line.from + (x - 8 - knob.width / 2) / (track.width - knob.width) * (line.to - line.from)) }
            onPressed: event => { line.forceActiveFocus(); go(event.x) }
            onPositionChanged: event => { if (pressed) go(event.x) }
        }
    }
    Text {
        id: number
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: 64 * line.big; horizontalAlignment: Text.AlignRight
        text: line.shown; color: Shade.of("#e7e3f5"); font.pixelSize: 16 * line.big
    }
}
