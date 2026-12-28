// What the first window shows: install, or look around first. And the keyboard, so typing is right in both.
import QtQuick
import "find.js" as Find

Item {
    id: start
    property string osName
    property string keyboard
    property bool two: false // English stays as well
    property var keyboards: []
    property string problem
    property var graphics: null // what live-graphics says about the card
    property string language: "en"
    property var words: ({}) // the texts in that language
    function t(text, ...parts) { return (words[text] || text).replace(/%(\d)/g, (all, n) => parts[n - 1] ?? all) }
    readonly property string driver: !graphics || !graphics.card ? "" : t(graphics.works ? "%1: NVIDIA's own driver is running, and gets installed too."
        : graphics.version !== "latest" ? "%1: the basic driver is running for now. NVIDIA's own driver gets installed."
        : "%1: uses the open driver. Good for everyday things, too slow for newer games.", graphics.card)
    property bool picking: false
    property bool opening: false
    property bool installed: false
    property bool room: false // the page about room for us is open
    signal install
    signal look
    signal restart
    signal pickKeyboard(string code)
    signal pickLanguage(string code)

    component Line: Text { width: parent.width; wrapMode: Text.WordWrap; color: "#c9c4dd"; font.pixelSize: 18; lineHeight: 1.3 }

    Column {
        visible: start.installed
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 64 }
        spacing: 20
        Text { width: parent.width; wrapMode: Text.WordWrap; color: "#ffffff"; font.pixelSize: 34; font.weight: Font.DemiBold; text: start.t("%1 is installed", start.osName) }
        Line { text: start.t("Restart to start using it, and log in with the password you just chose.") }
        Line { text: start.t("Pull the stick out as soon as the screen turns black. Otherwise the PC may start from the stick again.") }
        Row {
            spacing: 14; topPadding: 12
            PushButton { focus: start.installed; text: start.t("Restart now"); strong: true; onClicked: start.restart() }
            PushButton { text: start.t("Later"); onClicked: start.look() }
        }
        Line { font.pixelSize: 15; text: start.t("Files you made on this try-out desktop are gone after the restart.") }
        Line { font.pixelSize: 15; color: "#ffb4ab"; text: start.t(start.problem); visible: text !== "" }
    }

    Row { // names of languages are never translated: everybody finds their own
        visible: !start.picking && !start.installed && !start.room
        anchors { left: parent.left; top: parent.top; leftMargin: 52; topMargin: 20 } // on the left: messages come in at the top right
        spacing: 4
        Repeater {
            model: [["en", "English"], ["pt", "Português"], ["es", "Español"], ["fr", "Français"], ["de", "Deutsch"]]
            Rectangle {
                id: one
                required property var modelData
                readonly property bool now: start.language === modelData[0]
                width: name.implicitWidth + 24; height: 34; radius: 17
                color: now ? "#302c4f" : over.containsMouse ? "#25223f" : "transparent"
                border.width: activeFocus ? 3 : 0; border.color: "#ffffff"
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData[1]
                Accessible.checked: now
                Accessible.onPressAction: start.pickLanguage(modelData[0])
                Keys.onSpacePressed: start.pickLanguage(modelData[0])
                Keys.onReturnPressed: start.pickLanguage(modelData[0])
                Text { id: name; anchors.centerIn: parent; text: one.modelData[1]; color: one.now ? "#ffffff" : "#c9c4dd"; font.pixelSize: 15 }
                MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: start.pickLanguage(one.modelData[0]) }
            }
        }
    }

    Column {
        visible: !start.picking && !start.installed && !start.room
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 64 }
        spacing: 20
        Text { width: parent.width; wrapMode: Text.WordWrap; color: "#ffffff"; font.pixelSize: 34; font.weight: Font.DemiBold; text: start.t("%1 is running from your stick", start.osName) }
        Line { text: start.t("Look around as long as you like. Nothing on this PC changes, and anything you do here is gone after a restart.") }
        Line { text: start.t("Installing asks where to put it, and shows what happens to your drives before it starts. First copy files you cannot lose to another drive.") }
        Row {
            spacing: 14; topPadding: 12
            PushButton { focus: !start.installed; text: start.opening ? start.t("Opening the installer...") : start.t("Install %1", start.osName); strong: true; onClicked: start.install() }
            PushButton { text: start.t("Just try it"); onClicked: start.look() }
        }
        Line { font.pixelSize: 15; text: start.opening ? start.t("This can take a minute.") : start.t("To install later, search for \"Install\".") }
        PushButton { text: start.t("Keyboard: %1", start.keyboard); enabled: start.keyboards.length > 0; onClicked: { start.picking = true; search.text = ""; search.forceActiveFocus() } }
        Line { font.pixelSize: 15; visible: start.two; text: start.t("English stays too, for passwords and names. To change between them, click on the letters at the top right.") }
        Line { font.pixelSize: 15; text: start.driver; visible: text !== "" }
        Line { font.pixelSize: 15; color: "#ffb4ab"; text: start.t(start.problem); visible: text !== "" }
    }

    Column {
        id: picker
        visible: start.picking
        anchors { fill: parent; margins: 40 }
        spacing: 14
        Keys.onEscapePressed: start.picking = false
        Text { color: "#ffffff"; font.pixelSize: 26; font.weight: Font.DemiBold; text: start.t("Which keyboard do you have?") }
        Rectangle {
            width: parent.width; height: 48; radius: 12; color: "#1b1930"; border.width: search.activeFocus ? 2 : 1; border.color: search.activeFocus ? "#bba8ff" : "#8a85a3"
            TextInput {
                id: search
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                verticalAlignment: TextInput.AlignVCenter; color: "#ffffff"; font.pixelSize: 18; clip: true
                Accessible.role: Accessible.EditableText
                Accessible.name: start.t("Search your keyboard")
                onAccepted: if (list.count > 0) list.pick(list.model[Math.max(0, list.currentIndex)])
                onTextChanged: list.currentIndex = 0
                Keys.onDownPressed: list.incrementCurrentIndex()
                Keys.onUpPressed: list.decrementCurrentIndex()
            }
            Text { visible: search.text === ""; anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter } color: "#c9c4dd"; font.pixelSize: 18; text: start.t("Type a language or country") }
        }
        ListView {
            id: list
            function pick(row) { start.picking = false; start.pickKeyboard(row[0]) }
            width: parent.width; height: parent.height - 48 - 46 - 32 - 3 * parent.spacing; clip: true
            readonly property var known: Find.prepare(start.keyboards)
            model: Find.search(known, search.text)
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: ListView.view.width; height: 44; radius: 10
                color: ListView.isCurrentItem ? "#4a4458" : row.containsMouse ? "#2b2930" : "transparent"
                Accessible.role: Accessible.ListItem
                Accessible.name: modelData[1]
                Text { anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter } color: "#e7e3f5"; font.pixelSize: 17; text: parent.modelData[1] }
                MouseArea { id: row; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: list.pick(parent.modelData) }
            }
        }
        PushButton { text: start.t("Back"); onClicked: start.picking = false }
    }
}
