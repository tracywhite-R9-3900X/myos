// "Room": another system fills the drive, and the person can give us a part of it. Only what people see.
import QtQuick

FocusScope { // so that the button with "focus" really has the keyboard when the page opens
    id: page
    property string osName
    property var parts: [] // [{part, name, drive, size, used, most, problem}], from room.py
    property real need: 30e9
    readonly property bool possible: parts.some(one => !one.problem)
    property string start // "uefi" or "bios" when the other system starts in that way, and this stick did not
    property string working // the partition that gets smaller right now
    property string made // and which one it was
    property real progress: 0
    property real free: 0 // when it is done: how much
    property string problem
    signal make(string part, real size)
    signal go
    signal back

    readonly property var why: ({
        bitlocker: "Windows has locked this drive (BitLocker), so only Windows can make room on it. In Windows: right-click the Start button, then Disk Management, then right-click C: and Shrink Volume. Then start from this stick again.",
        locked: "This drive is locked with a password, so it cannot be made smaller from here.",
        four: "Drives in older PCs can have four parts at most, and this one is at its limit. Use another drive for " + osName + ".",
        fixed: "This drive is set up in a way that cannot be made smaller from here.",
        open: "This drive is open right now. Restart from the stick, then come here first.",
        asleep: "This system is only asleep. Start it, shut it down completely, then start from this stick again.",
        "windows-asleep": "Windows is only asleep, or was not shut down properly. Start it, hold the Shift key and click on Shut down. Then start from this stick again.",
        full: "There is not enough unused space here. Delete or move files in that system first.",
        several: "This system is spread over several drives, so it cannot be made smaller from here.",
        broken: "This drive has errors. Start that system and let it check the drive first.",
        restart: "The room is there, but the PC only sees it after a restart. Start from this stick again, then install.",
        failed: "That did not work. Start your other system to see that it is fine, then try again."
    })
    function gb(bytes) { return Math.floor(bytes / 1e9) + " GB" }

    component Line: Text { width: parent ? parent.width : 0; wrapMode: Text.WordWrap; color: "#c9c4dd"; font.pixelSize: 16; lineHeight: 1.25 }
    component Title: Text { width: parent ? parent.width : 0; wrapMode: Text.WordWrap; color: "#ffffff"; font.pixelSize: 30; font.weight: Font.DemiBold }

    Column { // while it works, and afterwards
        visible: page.working !== "" || page.free > 0
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 64 }
        spacing: 20
        Title { text: page.free > 0 ? page.gb(page.free) + " are free now" : "Making room..." }
        Line { font.pixelSize: 18; visible: page.free > 0; text: "Your other system and its files are where they were. In the installer, pick \"Share disk with other operating systems\"." }
        Line { font.pixelSize: 18; visible: page.free > 0 && page.parts.some(one => one.part === page.made && one.kind === "ntfs"); text: "The next time Windows starts, it checks its drive. That is normal, just let it finish." }
        Line { font.pixelSize: 18; visible: page.free === 0; text: "Leave the PC on until this is done. It takes a minute, or up to an hour when the drive is slow and full." }
        Rectangle {
            visible: page.free === 0
            width: parent.width; height: 10; radius: 5; color: "#3b3852"
            Rectangle {
                id: bar
                readonly property bool known: page.progress > 0
                width: known ? Math.max(10, parent.width * page.progress) : parent.width / 5; height: parent.height; radius: 5; color: "#bba8ff"
                NumberAnimation on x { running: page.visible && page.working !== "" && !bar.known; loops: Animation.Infinite; from: 0; to: bar.parent.width * 0.8; duration: 1800; easing.type: Easing.InOutSine; onStopped: bar.x = 0 }
            }
        }
        PushButton { visible: page.free > 0; focus: visible; strong: true; text: "Open the installer"; onClicked: page.go() }
    }

    LongPage {
        id: scroll
        visible: page.working === "" && page.free === 0
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 14
            Title { text: page.start ? "Start the stick in the other way first" : "Room for " + page.osName }
            Line { visible: page.start !== ""; font.pixelSize: 18; text: page.start === "uefi"
                ? "The Windows on this PC starts in the new way (UEFI), but the PC started this stick in the old way (BIOS). Installed like this, you could not pick Windows in the start menu."
                : "The system on this PC starts in the old way (BIOS), but the PC started this stick in the new way (UEFI). Installed like this, you could not pick it in the start menu." }
            Line { visible: page.start !== ""; font.pixelSize: 18; text: "Restart, and open the list of drives of your PC: usually with F8, F11, F12 or Esc, right after switching it on. The stick is in there twice. Pick the line "
                + (page.start === "uefi" ? "that starts with UEFI." : "without UEFI.") }
            Line { visible: page.start !== ""; text: "If the stick is in there only once, or you do not need the other system any more, you can go on." }
            Line { visible: page.start === ""; text: "Something is on this PC already, and it fills its drive. " + (page.possible
                ? "You can give " + page.osName + " a part of that drive. Nothing gets deleted: your system and your files stay."
                : "This is why " + page.osName + " cannot get a part of that drive yet:") }
            Line { visible: page.start === "" && page.possible; text: "First copy files you cannot lose to another drive, and plug in a laptop: a power cut in the middle can break things." }
            Repeater {
                model: page.start === "" ? page.parts : []
                Rectangle {
                    id: one
                    required property var modelData
                    readonly property string name: modelData.name || (modelData.problem === "locked" ? "A locked drive" : "Your files")
                    readonly property real most: Math.floor((modelData.most || 0) / 1e9)
                    readonly property real least: Math.ceil(page.need / 1e9)
                    property real gets: Math.max(least, Math.min(most, 100, Math.round(most * 0.6)))
                    width: parent.width; height: inside.height + 32; radius: 14; color: "#1b1930"
                    Column {
                        id: inside
                        anchors { left: parent.left; right: parent.right; margins: 18; verticalCenter: parent.verticalCenter }
                        spacing: 6
                        Text { width: parent.width; elide: Text.ElideRight; color: "#ffffff"; font.pixelSize: 19; font.weight: Font.DemiBold; text: one.name }
                        Line { text: (one.modelData.drive ? one.modelData.drive + ": " : "") + page.gb(one.modelData.size) + (one.modelData.used ? ", " + page.gb(one.modelData.used) + " in use" : "") }
                        Line { visible: text !== ""; color: "#ffd9a0"; text: one.modelData.problem ? page.why[one.modelData.problem] || page.why.failed : "" }
                        Slide {
                            visible: !one.modelData.problem
                            width: parent.width; from: one.least; to: one.most; step: 1; value: one.gets
                            title: page.osName + " gets"; shown: one.gets + " GB"; text: one.name + (one.name === "Your files" ? " keep " : " keeps ") + (Math.floor(one.modelData.size / 1e9) - one.gets) + " GB"
                            onMoved: value => one.gets = value
                        }
                        Item {
                            visible: !one.modelData.problem; width: parent.width; height: make.height
                            PushButton { id: make; anchors.right: parent.right; strong: true; text: "Make room"; onClicked: page.make(one.modelData.part, one.modelData.size - one.gets * 1e9) }
                        }
                    }
                }
            }
        }
    }
    Text {
        visible: buttons.visible && text !== ""
        anchors { left: parent.left; right: buttons.left; verticalCenter: buttons.verticalCenter; leftMargin: 40; rightMargin: 20 }
        color: "#ffb4ab"; font.pixelSize: 15; wrapMode: Text.WordWrap; text: page.problem ? page.why[page.problem] || page.why.failed : ""
    }
    Row {
        id: buttons
        visible: page.working === "" && page.free === 0
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        spacing: 14
        PushButton { text: "Back"; focus: buttons.visible; onClicked: page.back() }
        PushButton { text: page.start ? "Go on like this" : "Use another drive, or erase one"; onClicked: page.go() }
    }
    Keys.onEscapePressed: if (working === "") back()
}
