// "Emoji": pick one and it is written where you were typing. Type to search, the arrow keys move, Enter picks. Only what people see.
import QtQuick
import "words.js" as L
import "shades.js" as Shade

Rectangle {
    id: root
    property real big: 1
    property var groups: [] // [sign, [[emoji, name, other words, five skin tones or nothing], ...]], from build/emoji.py
    property var recent: []
    property int tone: 0
    signal pick(string emoji)
    signal chooseTone(int tone)
    signal done

    property int group: 0 // 0: the last ones used
    readonly property var known: { const all = {}; for (const [, list] of groups) for (const one of list) { all[one[0]] = one; for (const toned of one[3]) all[toned] = [toned, one[1], one[2], []] } return all }
    function plain(text) { return text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") } // "coracao" finds "coração"
    readonly property var search: { const all = []; for (const [, list] of groups) for (const one of list) all.push([one, " " + plain(one[1]), " " + plain(one[2])]); return all }
    readonly property var shown: {
        const words = plain(field.text).split(/\s+/).filter(word => word)
        if (words.length > 0) {
            const best = [], good = [], rest = []
            for (const [one, name, more] of search) {
                if (words.every(word => name.includes(" " + word))) best.push(one)
                else if (words.every(word => name.includes(" " + word) || more.includes(" " + word))) good.push(one)
                else if (words.every(word => name.includes(word) || more.includes(word))) rest.push(one)
            }
            return best.concat(good, rest)
        }
        return group === 0 ? recent.map(emoji => known[emoji]).filter(one => one) : (groups[group - 1] || ["", []])[1]
    }
    function sign(one) { return tone > 0 && one[3].length === 5 ? one[3][tone - 1] : one[0] }
    onShownChanged: { grid.currentIndex = 0; grid.positionViewAtBeginning() }

    color: Shade.of("#0f0e1c")
    focus: true
    Component.onCompleted: field.forceActiveFocus()

    Rectangle {
        id: line
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18; topMargin: 44 }
        height: 44 * root.big; radius: height / 2; color: Shade.of("#1b1930"); border.width: field.activeFocus ? 2 : 1; border.color: field.activeFocus ? Shade.of("#bba8ff") : Shade.of("#8a85a3")
        TextInput {
            id: field
            anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
            verticalAlignment: TextInput.AlignVCenter; clip: true; maximumLength: 60
            color: Shade.of("#ffffff"); selectionColor: Shade.of("#6750d0"); font.pixelSize: 17 * root.big
            Accessible.role: Accessible.EditableText; Accessible.name: L.t("Search emoji")
            Keys.onPressed: event => {
                const steps = { [Qt.Key_Left]: () => grid.moveCurrentIndexLeft(), [Qt.Key_Right]: () => grid.moveCurrentIndexRight(), [Qt.Key_Up]: () => grid.moveCurrentIndexUp(), [Qt.Key_Down]: () => grid.moveCurrentIndexDown() }
                if (steps[event.key]) steps[event.key]()
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { if (root.shown[grid.currentIndex]) root.pick(root.sign(root.shown[grid.currentIndex])) }
                else if (event.key === Qt.Key_Tab && !field.text) root.group = (root.group + 1) % (root.groups.length + 1)
                else if (event.key === Qt.Key_Backtab && !field.text) root.group = (root.group + root.groups.length) % (root.groups.length + 1)
                else if (event.key === Qt.Key_Escape) { if (field.text) field.text = ""; else root.done() }
                else return
                event.accepted = true
            }
            Text { anchors { fill: parent } verticalAlignment: Text.AlignVCenter; visible: !field.text; text: L.t("Search emoji"); color: Shade.of("#a7a2bd"); font: field.font }
        }
    }
    Row {
        id: tabs
        anchors { left: parent.left; right: parent.right; top: line.bottom; margins: 18; topMargin: 10 }
        opacity: field.text ? 0.4 : 1
        Repeater {
            model: [""].concat(root.groups.map(one => one[0]))
            Rectangle {
                id: tab
                required property string modelData
                required property int index
                width: tabs.width / (root.groups.length + 1); height: 38 * root.big; radius: 10
                color: root.group === index && !field.text ? Shade.of("#403b66") : over.containsMouse ? Shade.of("#25223f") : "transparent"
                Accessible.role: Accessible.PageTab; Accessible.name: index === 0 ? L.t("Last used") : modelData; Accessible.onPressAction: over.choose()
                Text { visible: tab.index > 0; anchors.centerIn: parent; text: tab.modelData; font.pixelSize: 21 * root.big; font.family: "Noto Color Emoji" }
                Item { // a clock, for the last ones used
                    visible: tab.index === 0; anchors.centerIn: parent; width: 19 * root.big; height: width
                    Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: 2; border.color: Shade.of("#c9c4dd") }
                    Rectangle { x: parent.width / 2 - 1; y: parent.height * 0.24; width: 2; height: parent.height * 0.3; color: Shade.of("#c9c4dd") }
                    Rectangle { x: parent.width / 2 - 1; y: parent.height / 2 - 1; width: parent.width * 0.28; height: 2; color: Shade.of("#c9c4dd") }
                }
                MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: choose(); function choose() { field.text = ""; root.group = tab.index; field.forceActiveFocus() } }
            }
        }
    }
    GridView {
        id: grid
        anchors { left: parent.left; right: parent.right; top: tabs.bottom; bottom: foot.top; margins: 18; topMargin: 8; bottomMargin: 6 }
        clip: true; boundsBehavior: Flickable.StopAtBounds; keyNavigationWraps: false
        readonly property int across: Math.max(4, Math.floor(width / (50 * root.big)))
        cellWidth: width / across; cellHeight: 48 * root.big
        model: root.shown
        delegate: Rectangle {
            id: cell
            required property var modelData
            required property int index
            width: grid.cellWidth; height: grid.cellHeight; radius: 10
            color: GridView.isCurrentItem ? Shade.of("#403b66") : "transparent"
            Accessible.role: Accessible.Button; Accessible.name: modelData[1]; Accessible.onPressAction: root.pick(root.sign(modelData))
            Text { anchors.centerIn: parent; text: root.sign(cell.modelData); font.pixelSize: 28 * root.big; font.family: "Noto Color Emoji" }
            // Only a mouse that moves: one that lies still under the window should not take over from the keyboard.
            MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: grid.currentIndex = cell.index; onClicked: root.pick(root.sign(cell.modelData)) }
        }
    }
    Text {
        anchors.centerIn: grid; width: grid.width - 40; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
        visible: root.shown.length === 0 && root.groups.length > 0
        text: field.text ? L.t("Nothing found. Try another word.") : L.t("The ones you use show up here."); color: Shade.of("#c9c4dd"); font.pixelSize: 16 * root.big
    }
    Item {
        id: foot
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 18; bottomMargin: 12 }
        height: 32 * root.big
        Text {
            anchors { left: parent.left; right: tones.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            text: root.shown[grid.currentIndex] ? root.shown[grid.currentIndex][1] : ""; color: Shade.of("#c9c4dd"); font.pixelSize: 15 * root.big; elide: Text.ElideRight
        }
        Row {
            id: tones
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 2
            Repeater {
                model: ["#ffcc22", "#f7dece", "#f3d2a2", "#d5ab88", "#af7e57", "#7c533e"]
                Rectangle {
                    id: dot
                    required property string modelData
                    required property int index
                    width: 26 * root.big; height: width; radius: width / 2; color: "transparent"; border.width: root.tone === index ? 2 : 0; border.color: Shade.of("#ffffff")
                    Accessible.role: Accessible.RadioButton; Accessible.name: L.t("Skin tone %1", index + 1); Accessible.checked: root.tone === index; Accessible.onPressAction: root.chooseTone(index)
                    Rectangle { anchors.centerIn: parent; width: 16 * root.big; height: width; radius: width / 2; color: dot.modelData }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.chooseTone(dot.index) }
                }
            }
        }
    }
}
