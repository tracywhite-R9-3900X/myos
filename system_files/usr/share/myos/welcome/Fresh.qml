// "Fresh start": the system and its settings like new, personal files stay. Only what people see.
import QtQuick

Rectangle {
    id: root
    property bool apps: false
    property bool busy: false
    property string problem
    property real big: 1
    signal start(bool apps)
    signal done

    color: "#0f0e1c"
    focus: true
    Keys.onPressed: event => {
        if (![Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Return, Qt.Key_Enter, Qt.Key_Tab].includes(event.key) || !root.activeFocus) return
        appsToo.forceActiveFocus(Qt.TabFocusReason)
        event.accepted = true
    }
    Keys.onEscapePressed: root.done()

    component Body: Text { color: "#c9c4dd"; font.pixelSize: 17 * root.big; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2 }
    component Part: Rectangle {
        property string title
        property string text
        width: parent.width; height: words.height + 28; radius: 14; color: "#1b1930"
        Column {
            id: words
            anchors { left: parent.left; right: parent.right; margins: 18; verticalCenter: parent.verticalCenter }
            spacing: 4
            Text { text: parent.parent.title; color: "#ffffff"; font.pixelSize: 18 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
            Body { text: parent.parent.text; font.pixelSize: 16 * root.big }
        }
    }

    Flickable {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; bottomMargin: 16 }
        contentHeight: all.height; clip: contentHeight > height; interactive: contentHeight > height
        Column {
            id: all
            width: parent.width; spacing: 14
            Text { text: "Fresh start"; color: "#ffffff"; font.pixelSize: 30 * root.big; font.weight: Font.DemiBold }
            Body { text: "For when something is wrong and you do not know what. It takes a restart." }
            Part { title: "This stays"; text: "Your files, your account and password, Wi-Fi, printers, language and keyboard." }
            Part { title: "This is like new"; text: "The look, the shortcuts and all settings. Your old ones go into the folder \"Old settings\"." }
            Toggle {
                id: appsToo
                width: parent.width; big: root.big; on: root.apps
                title: "Apps like new too"
                text: "Removes the apps and Windows programs you added. Logins and game progress go into that folder too."
                onToggled: on => root.apps = on
                onActiveFocusChanged: if (activeFocus) scroll.contentY = Math.max(0, all.height - scroll.height)
            }
        }
    }
    Text {
        anchors { left: parent.left; right: buttons.left; verticalCenter: buttons.verticalCenter; leftMargin: 40; rightMargin: 20 }
        text: root.problem; visible: text !== ""; color: "#ffb4ab"; font.pixelSize: 16 * root.big; wrapMode: Text.WordWrap
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        spacing: 14
        PushButton { big: root.big; text: "Not now"; onClicked: root.done() }
        PushButton { big: root.big; strong: true; text: "Restart and start fresh"; enabled: !root.busy; onClicked: root.start(root.apps) }
    }
}
