// "Windows and animations": sliders and buttons, a drawing that follows them, and the real desktop too. Only what people see.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property var info: null // {gaps, frame, corners, glass, speed, glow, open, move, calm}
    property var past: []   // what was changed here, to take it back: [[name, value before], ...]
    property string problem
    property real big: 1
    signal change(string what, var value)
    signal tryIt
    signal reset
    signal done

    readonly property var now: info || ({ gaps: 4, frame: 2, corners: 12, glass: 0, speed: 100, glow: true, open: "grow", move: "smooth", calm: false })
    property string sliding: "" // the slider that moves now, and where it started
    property var before
    function show(what, value) { const next = Object.assign({}, now); next[what] = value; info = next }
    function slide(what, value) { if (sliding !== what) { sliding = what; before = now[what] } show(what, value) }
    function settle(what) {
        if (sliding !== what) return
        sliding = ""
        if (now[what] !== before) { past = past.concat([[what, before]]); change(what, now[what]) }
    }
    function pick(what, value) {
        if (now[what] === value) { if (what === "open") tryIt(); return }
        past = past.concat([[what, now[what]]]); show(what, value); change(what, value)
    }
    function undo() {
        if (past.length === 0) return
        const last = past[past.length - 1]
        past = past.slice(0, -1); show(last[0], last[1]); change(last[0], last[1])
    }

    color: Shade.of("#0f0e1c")
    focus: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Z && event.modifiers & Qt.ControlModifier) { root.undo(); event.accepted = true; return }
        Keyboard.step(root, root.Window.activeFocusItem, event)
    }
    Keys.onEscapePressed: root.done()

    component Choices: Item {
        id: line
        property string what
        property string title
        property string text
        property var all // [[name, text], ...]
        width: parent.width; height: words.height + row.height + 24
        Column {
            id: words
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 14; rightMargin: 14; topMargin: 6 }
            spacing: 2
            Text { text: line.title; color: Shade.of("#ffffff"); font.pixelSize: 17 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
            Text { visible: text !== ""; text: line.text; color: Shade.of("#c9c4dd"); font.pixelSize: 15 * root.big; width: parent.width; wrapMode: Text.WordWrap }
        }
        Flow {
            id: row
            anchors { left: words.left; right: words.right; top: words.bottom; topMargin: 8 }
            spacing: 10
            Repeater {
                model: line.all
                PushButton {
                    required property var modelData
                    big: root.big; text: modelData[1]; strong: root.now[line.what] === modelData[0]
                    Accessible.role: Accessible.RadioButton; Accessible.name: line.title + ": " + text; Accessible.checkable: true; Accessible.checked: strong
                    onClicked: root.pick(line.what, modelData[0])
                }
            }
        }
    }

    Text {
        id: heading
        anchors { left: parent.left; top: parent.top; right: parent.right; margins: 40; topMargin: 32 }
        text: L.t("Windows and animations"); color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold; wrapMode: Text.WordWrap
    }

    // A small desktop that shows it at once, while a slider still moves. Corners, frame and space have their real size.
    Rectangle {
        id: small
        anchors { left: parent.left; right: parent.right; top: heading.bottom; leftMargin: 40; rightMargin: 40; topMargin: 14 }
        height: Math.min(170, root.height * 0.26); radius: 14; clip: true
        gradient: Gradient { GradientStop { position: 0; color: "#0a0c22" } GradientStop { position: 1; color: "#4a2d83" } }
        readonly property real gap: root.now.gaps
        readonly property real frame: root.now.frame
        readonly property real round: root.now.corners
        Repeater {
            model: 2
            Item {
                id: pane
                required property int index
                readonly property bool front: index === 0
                z: front ? 1 : 0
                readonly property real space: (small.width - 72 - small.gap) / 2
                x: 36 + index * (space + small.gap); y: 22
                width: space; height: small.height - 44
                Repeater { // the glow, as rings that fade
                    model: pane.front && root.now.glow ? 10 : 0
                    Rectangle {
                        required property int index
                        anchors { fill: parent; margins: -2 * (index + 1) }
                        radius: small.round + 2 * (index + 1); color: "transparent"
                        border.width: 2; border.color: Qt.rgba(0.48, 0.36, 1, 0.42 * (1 - index / 10))
                    }
                }
                Rectangle { anchors.fill: parent; radius: small.round; color: pane.front ? "#bba8ff" : "#8a85a3"; visible: small.frame > 0 }
                Rectangle {
                    anchors { fill: parent; margins: small.frame }
                    radius: Math.max(0, small.round - small.frame); color: "#1b1930"
                    Column {
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                        spacing: 9
                        Repeater { model: [0.45, 0.9, 0.75, 0.85]; Rectangle { required property real modelData; required property int index; width: parent.width * modelData; height: index === 0 ? 8 : 5; radius: height / 2; color: index === 0 ? "#bba8ff" : "#3b3852" } }
                    }
                }
            }
        }
        Rectangle { // a menu on top, for how much shines through
            anchors { right: parent.right; bottom: parent.bottom; margins: 12 }
            width: 190; height: 78; radius: 12; color: Qt.rgba(0.145, 0.133, 0.247, 1 - root.now.glass / 100)
            border.width: 1; border.color: "#5a5478"
            Text { anchors.centerIn: parent; text: L.t("A menu"); color: "#e7e3f5"; font.pixelSize: 14 }
        }
    }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: small.bottom; bottom: buttons.top; leftMargin: 26; rightMargin: 26; topMargin: 12; bottomMargin: 14 }
        Column {
            width: scroll.room; spacing: 4
            Text {
                visible: root.now.calm; width: parent.width; leftPadding: 14; bottomPadding: 6; wrapMode: Text.WordWrap
                text: L.t("\"Less movement\" is on, so nothing glides now. Switch it off in \"Easier to see and use\".")
                color: Shade.of("#ffcf70"); font.pixelSize: 15 * root.big
            }
            Choices {
                what: "open"; title: L.t("How windows open"); text: L.t("Click one to see it with an example window.")
                all: [["grow", L.t("Grow")], ["fade", L.t("Fade")], ["rise", L.t("Rise")], ["unfold", L.t("Unfold")], ["stardust", L.t("Stardust")]]
            }
            Choices { what: "move"; title: L.t("How things move"); all: [["calm", L.t("Calm")], ["smooth", L.t("Smooth")], ["bouncy", L.t("Bouncy")]] }
            Slide {
                width: parent.width; big: root.big; title: L.t("Speed"); from: 25; to: 300; step: 25; value: root.now.speed; shown: value + " %"
                onMoved: v => root.slide("speed", v); onPicked: root.settle("speed")
            }
            Slide {
                width: parent.width; big: root.big; title: L.t("Round corners"); to: 24; value: root.now.corners
                onMoved: v => root.slide("corners", v); onPicked: root.settle("corners")
            }
            Slide {
                width: parent.width; big: root.big; title: L.t("Frame"); to: 8; value: root.now.frame
                onMoved: v => root.slide("frame", v); onPicked: root.settle("frame")
            }
            Slide {
                width: parent.width; big: root.big; title: L.t("Space between windows"); text: L.t("For windows side by side."); to: 32; value: root.now.gaps
                onMoved: v => root.slide("gaps", v); onPicked: root.settle("gaps")
            }
            Slide {
                width: parent.width; big: root.big; title: L.t("See-through menus"); text: L.t("What is behind them is blurred."); to: 50; step: 5; value: root.now.glass; shown: value + " %"
                onMoved: v => root.slide("glass", v); onPicked: root.settle("glass")
            }
            Toggle {
                width: parent.width; big: root.big; title: L.t("Glow"); text: L.t("A soft light around the window you are in."); on: root.now.glow
                onToggled: on => root.pick("glow", on)
            }
        }
    }
    Text {
        anchors { left: parent.left; right: buttons.left; verticalCenter: buttons.verticalCenter; leftMargin: 40; rightMargin: 20 }
        text: root.problem; visible: text !== ""; color: Shade.of("#ffb4ab"); font.pixelSize: 16 * root.big; wrapMode: Text.WordWrap
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 28 }
        spacing: 12
        PushButton { big: root.big; text: L.t("Like new"); onClicked: { root.past = []; root.reset() } }
        PushButton { big: root.big; text: L.t("Undo"); enabled: root.past.length > 0; onClicked: root.undo() }
        PushButton { big: root.big; strong: true; text: L.t("Done"); onClicked: root.done() }
    }
}
