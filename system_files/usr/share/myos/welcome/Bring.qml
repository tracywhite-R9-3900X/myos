// "Bring my files over": from the drive of another system to this one. Only what people see: BringShell.qml does the work.
import QtQuick

Rectangle {
    id: root
    property string step: "drives" // drives, people, what, copying, end
    property bool busy: false // looking for drives, or opening one
    property var drives: []
    property var people: []
    property var things: [] // [{what, files, size, unreadable, from}]
    property var off: ({}) // what should stay where it is
    property bool counting: false
    property real room: 0 // bytes that may be used here
    property var progress: ({ state: "none" })
    property string problem
    property real big: 1
    readonly property var chosen: things.filter(t => !off[t.what])
    readonly property real needed: chosen.reduce((sum, t) => sum + t.size, 0)
    signal look
    signal open(var drive)
    signal pick(var person)
    signal copy(var what)
    signal stop
    signal showFiles
    signal done

    color: "#141218"
    focus: true
    onStepChanged: root.forceActiveFocus()
    // No frame around anything until someone uses the keyboard.
    Keys.onPressed: event => {
        if (![Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Return, Qt.Key_Enter, Qt.Key_Tab].includes(event.key) || !root.activeFocus) return
        const first = root.nextItemInFocusChain(true)
        if (first) first.forceActiveFocus(Qt.TabFocusReason)
        event.accepted = true
    }
    function size(bytes) {
        if (bytes >= 1e9) return (bytes / 1e9).toFixed(1) + " GB"
        return bytes >= 1e6 ? Math.round(bytes / 1e6) + " MB" : "less than 1 MB"
    }
    function amount(n, one, many) { return n.toLocaleString(Qt.locale("en_US"), "f", 0) + " " + (n === 1 ? one : many) }

    component Title: Text { color: "#ffffff"; font.pixelSize: 30 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
    component Body: Text { color: "#cac4d0"; font.pixelSize: 17 * root.big; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2 }
    component Choice: Rectangle {
        id: choice
        property string title
        property string text
        signal clicked
        width: parent.width; height: words.height + 26; radius: 14
        color: area.containsMouse || activeFocus ? "#2b2831" : "#211f26"
        border.width: activeFocus ? 3 : 1; border.color: activeFocus ? "#ffffff" : "#49454f"
        activeFocusOnTab: visible && enabled
        opacity: enabled ? 1 : 0.5
        Accessible.role: Accessible.Button
        Accessible.name: title
        Accessible.description: text
        Accessible.onPressAction: clicked()
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: choice.clicked() }
        Column {
            id: words
            anchors { left: parent.left; right: parent.right; margins: 18; verticalCenter: parent.verticalCenter }
            spacing: 3
            Text { text: choice.title; color: "#ffffff"; font.pixelSize: 18 * root.big; font.weight: Font.DemiBold; width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText }
            Text { text: choice.text; color: "#cac4d0"; font.pixelSize: 15 * root.big; width: parent.width; wrapMode: Text.WordWrap; visible: text !== ""; textFormat: Text.PlainText }
        }
    }

    // 1. Which drive, and whose files
    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 40 }
        visible: root.step === "drives" || root.step === "people"; spacing: 14
        Title { text: root.step === "people" ? "Whose files?" : "Where are your files now?" }
        Body {
            text: root.step === "people" ? "These people have files on that drive."
                : root.busy && root.drives.length === 0 ? "Looking for drives..."
                : root.drives.length === 0 ? "No other drive found. Plug in the drive or stick with your files, then look again."
                : "It is only read. Nothing on that drive changes, and nothing you already have here is replaced."
        }
        Item { width: 1; height: 2 }
        Flickable {
            width: parent.width; height: Math.min(contentHeight, root.height - 100 - 170 * root.big); contentHeight: list.height; clip: contentHeight > height; interactive: contentHeight > height
            Column {
                id: list
                width: parent.width; spacing: 10
                Repeater {
                    model: root.step === "drives" ? root.drives : []
                    Choice {
                        required property var modelData
                        enabled: !root.busy
                        title: (modelData.windows ? "Windows" : "Another Linux") + (modelData.stick ? ", on a stick or outside drive" : "")
                        text: (modelData.name && modelData.name !== "Basic data partition" ? "\"" + modelData.name + "\", " : "") + root.size(modelData.size) + (modelData.locked ? ". Locked with BitLocker." : "")
                        onClicked: root.open(modelData)
                    }
                }
                Repeater {
                    model: root.step === "people" ? root.people : []
                    Choice {
                        required property var modelData
                        enabled: !root.busy && !modelData.closed
                        title: modelData.name; text: modelData.closed ? "These files belong to someone else and cannot be opened." : ""
                        onClicked: root.pick(modelData)
                    }
                }
            }
        }
        Body { visible: root.busy && root.drives.length > 0; text: "Opening it. For a drive inside this PC you need your password." }
    }

    // 2. What to bring
    Flickable {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: notice.visible ? notice.top : buttons.top; margins: 40; bottomMargin: 10 }
        visible: root.step === "what"
        contentHeight: what.height; clip: contentHeight > height; interactive: contentHeight > height
        function show(line) { // with the keyboard, the line one is on stays in sight
            const top = line.mapToItem(what, 0, 0).y
            if (top < contentY) contentY = Math.max(0, top - 20)
            else if (top + line.height > contentY + height) contentY = Math.min(contentHeight - height, top + line.height + 20 - height)
        }
        Column {
            id: what
            width: parent.width; spacing: 12
            Title { text: "What should come over?" }
            Body {
                text: root.counting && root.things.length === 0 ? "Counting. This can take a minute on an older drive..."
                    : root.things.length === 0 ? "There are no files in the usual folders there."
                    : "They go into the folders with the same name here. Programs do not come along: they need to be installed again."
            }
            Grid {
                width: parent.width; columns: 2; columnSpacing: 12; rowSpacing: 4; topPadding: 6
                Repeater {
                    model: root.things
                    Toggle {
                        required property var modelData
                        width: (parent.width - 12) / 2; big: root.big
                        title: modelData.what
                        text: modelData.what === "Bookmarks" ? modelData.files + ", from " + modelData.from.filter((n, i, all) => all.indexOf(n) === i).join(" and ")
                            : root.amount(modelData.files, "file", "files") + ", " + root.size(modelData.size)
                        on: !root.off[modelData.what]
                        onActiveFocusChanged: if (activeFocus) scroll.show(this)
                        onToggled: on => { const now = Object.assign({}, root.off); now[modelData.what] = !on; root.off = now }
                    }
                }
            }
            Body {
                readonly property int online: { const one = root.things.find(t => t.what === "OneDrive"); return one ? one.unreadable : 0 }
                visible: online > 0; font.pixelSize: 15 * root.big
                text: root.amount(online, "file is", "files are") + " only in OneDrive and not on that drive. You can get " + (online === 1 ? "it" : "them") + " at onedrive.com."
            }
        }
    }

    // 3. Copying, and how it ended
    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 40 }
        visible: root.step === "copying"; spacing: 18
        Title { text: root.progress.state === "copying" ? "Copying " + (root.progress.folder || "") : root.progress.state === "bookmarks" ? "Bringing your bookmarks" : "Getting ready" }
        Rectangle {
            width: parent.width; height: 14; radius: 7; color: "#2b2831"
            Accessible.role: Accessible.ProgressBar
            Accessible.name: "How far it is"
            Rectangle { height: parent.height; radius: 7; color: "#d0bcff"; width: root.progress.total > 0 ? Math.max(14, parent.width * Math.min(1, root.progress.size / root.progress.total)) : 14; Behavior on width { NumberAnimation { duration: 400 } } }
        }
        Body { text: root.progress.total > 0 ? root.size(root.progress.size) + " of " + root.size(root.progress.total) : "Looking at the files..." }
        Body { text: "You can close this window and use the PC. A message tells you when it is done." }
    }
    Column {
        id: end
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 40 }
        visible: root.step === "end"; spacing: 16
        readonly property var p: root.progress
        readonly property int here: (p.copied || 0) + (p.same || 0)
        Title { text: ({ done: "Your files are here", stopped: "Stopped", full: "This drive is full", gone: "The old drive is gone" })[end.p.state] || "" }
        Body {
            text: end.p.state === "done" ? root.amount(end.here, "file", "files") + " came over. Nothing on the old drive changed, so your files are there too."
                : end.p.state === "full" ? "Not everything came over. Make room here, or bring fewer folders. What is here already is skipped next time."
                : end.p.state === "gone" ? "It was pulled out, or it stopped answering. Plug it in again and start over: what is here already is skipped."
                : "What came over stays here. Start again any time: what is here already is skipped."
        }
        Body {
            visible: (end.p.bookmarks || 0) > 0
            text: end.p.firefox ? root.amount(end.p.bookmarks || 0, "bookmark is", "bookmarks are") + " in Firefox the next time you open it."
                : "Your bookmarks are in Documents, as a file. In Firefox: menu, Bookmarks, Manage bookmarks, Import and Backup, Import Bookmarks from HTML."
        }
        Body { visible: (end.p.online || 0) > 0; text: root.amount(end.p.online || 0, "file was", "files were") + " only in OneDrive. Get " + (end.p.online === 1 ? "it" : "them") + " at onedrive.com." }
        Body { visible: (end.p.failed || 0) > 0; text: root.amount(end.p.failed || 0, "file", "files") + " could not be read. There is a list in your home folder." }
    }

    Text {
        id: notice
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 40; rightMargin: 40; bottomMargin: 46 + 46 * root.big }
        text: root.problem || (root.step === "what" && !root.counting && root.needed > root.room ? "That does not fit: there is room for " + root.size(Math.max(0, root.room)) + " here. Switch something off." : "")
        visible: text !== ""; color: "#ffb4ab"; font.pixelSize: 16 * root.big; wrapMode: Text.WordWrap
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        spacing: 14
        PushButton { big: root.big; text: "Look again"; visible: root.step === "drives"; enabled: !root.busy; onClicked: root.look() }
        PushButton { big: root.big; text: "Back"; visible: root.step === "people" || root.step === "what"; onClicked: root.look() }
        PushButton { big: root.big; text: "Close"; visible: root.step === "drives"; onClicked: root.done() }
        PushButton { big: root.big; text: "Stop"; visible: root.step === "copying"; onClicked: root.stop() }
        PushButton { big: root.big; text: "Show my files"; visible: root.step === "end"; onClicked: root.showFiles() }
        PushButton {
            big: root.big; strong: true; visible: root.step === "what"
            text: root.counting ? "Counting..." : "Bring them over"
            enabled: !root.counting && root.chosen.length > 0 && root.needed <= root.room
            onClicked: root.copy(root.chosen.map(t => t.what))
        }
        PushButton { big: root.big; strong: true; text: root.step === "copying" ? "Close" : "Done"; visible: root.step === "copying" || root.step === "end"; onClicked: root.done() }
    }
}
