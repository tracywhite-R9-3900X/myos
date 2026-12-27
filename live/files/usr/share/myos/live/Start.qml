// What the first window shows: install, or look around first. And the keyboard, so typing is right in both.
import QtQuick

Item {
    id: start
    property string osName
    property string keyboard
    property bool two: false // English stays as well
    property var keyboards: []
    property string problem
    property string graphics
    property bool picking: false
    property bool opening: false
    property bool installed: false
    signal install
    signal look
    signal restart
    signal pickKeyboard(string code)

    component Line: Text { width: parent.width; wrapMode: Text.WordWrap; color: "#c9c4dd"; font.pixelSize: 18; lineHeight: 1.3 }

    Column {
        visible: start.installed
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 64 }
        spacing: 20
        Text { width: parent.width; wrapMode: Text.WordWrap; color: "#ffffff"; font.pixelSize: 34; font.weight: Font.DemiBold; text: start.osName + " is installed" }
        Line { text: "Restart to start using it, and log in with the password you just chose." }
        Line { text: "Pull the stick out as soon as the screen turns black. Otherwise the PC may start from the stick again." }
        Row {
            spacing: 14; topPadding: 12
            PushButton { focus: start.installed; text: "Restart now"; strong: true; onClicked: start.restart() }
            PushButton { text: "Later"; onClicked: start.look() }
        }
        Line { font.pixelSize: 15; text: "Files you made on this try-out desktop are gone after the restart." }
        Line { font.pixelSize: 15; color: "#ffb4ab"; text: start.problem; visible: text !== "" }
    }

    Column {
        visible: !start.picking && !start.installed
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 64 }
        spacing: 20
        Text { width: parent.width; wrapMode: Text.WordWrap; color: "#ffffff"; font.pixelSize: 34; font.weight: Font.DemiBold; text: start.osName + " is running from your stick" }
        Line { text: "Look around as long as you like. Nothing on this PC changes, and anything you do here is gone after a restart." }
        Line { text: "Installing asks where to put it, and shows what happens to your drives before it starts. First copy files you cannot lose to another drive." }
        Row {
            spacing: 14; topPadding: 12
            PushButton { focus: !start.installed; text: start.opening ? "Opening the installer..." : "Install " + start.osName; strong: true; onClicked: start.install() }
            PushButton { text: "Just try it"; onClicked: start.look() }
        }
        Line { font.pixelSize: 15; text: start.opening ? "This can take a minute." : "To install later, search for \"Install\"." }
        PushButton { text: "Keyboard: " + start.keyboard; enabled: start.keyboards.length > 0; onClicked: { start.picking = true; search.text = ""; search.forceActiveFocus() } }
        Line { font.pixelSize: 15; visible: start.two; text: "English stays too, for passwords and names. To change between them, click on the letters at the top right." }
        Line { font.pixelSize: 15; text: start.graphics; visible: text !== "" }
        Line { font.pixelSize: 15; color: "#ffb4ab"; text: start.problem; visible: text !== "" }
    }

    Column {
        id: picker
        visible: start.picking
        anchors { fill: parent; margins: 40 }
        spacing: 14
        Keys.onEscapePressed: start.picking = false
        Text { color: "#ffffff"; font.pixelSize: 26; font.weight: Font.DemiBold; text: "Which keyboard do you have?" }
        Rectangle {
            width: parent.width; height: 48; radius: 12; color: "#1b1930"; border.width: search.activeFocus ? 2 : 1; border.color: search.activeFocus ? "#bba8ff" : "#8a85a3"
            TextInput {
                id: search
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                verticalAlignment: TextInput.AlignVCenter; color: "#ffffff"; font.pixelSize: 18; clip: true
                Accessible.role: Accessible.EditableText
                Accessible.name: "Search your keyboard"
                onAccepted: if (list.count > 0) list.pick(list.model[Math.max(0, list.currentIndex)])
                onTextChanged: list.currentIndex = 0
                Keys.onDownPressed: list.incrementCurrentIndex()
                Keys.onUpPressed: list.decrementCurrentIndex()
            }
            Text { visible: search.text === ""; anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter } color: "#c9c4dd"; font.pixelSize: 18; text: "Type a language or country" }
        }
        ListView {
            id: list
            function pick(row) { start.picking = false; start.pickKeyboard(row.code) }
            width: parent.width; height: parent.height - 48 - 46 - 32 - 3 * parent.spacing; clip: true
            // Names that begin with what was typed come first.
            model: {
                const typed = search.text.trim().toLowerCase(), at = row => row.name.toLowerCase().indexOf(typed)
                const found = start.keyboards.filter(row => at(row) >= 0)
                return found.filter(row => at(row) === 0).concat(found.filter(row => at(row) > 0))
            }
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: ListView.view.width; height: 44; radius: 10
                color: ListView.isCurrentItem ? "#4a4458" : row.containsMouse ? "#2b2930" : "transparent"
                Accessible.role: Accessible.ListItem
                Accessible.name: modelData.name
                Text { anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter } color: "#e7e3f5"; font.pixelSize: 17; text: parent.modelData.name }
                MouseArea { id: row; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: list.pick(parent.modelData) }
            }
        }
        PushButton { text: "Back"; onClicked: start.picking = false }
    }
}
