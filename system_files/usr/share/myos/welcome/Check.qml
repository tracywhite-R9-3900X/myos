// "Check for malware": what was found in a program that someone wants to open, or in files that someone picked.
// Only what people see. Never says that something is safe: nobody can know that.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    // From malware.py: result (looking, known, odd, none, nolist, failed), name, kind, rule, author, file, looked, found, more
    property var found: ({ result: "looking" })
    property string subject // what is being looked at
    property bool opening: false // someone wanted to open it, and it waits for an answer
    property bool told: false // "Show more" was pressed
    property bool trashed: false
    property string problem
    property real big: 1
    signal openAnyway
    signal trash
    signal done
    onTrashedChanged: close.forceActiveFocus() // the button that was pressed is gone
    readonly property bool bad: found.result === "known" || found.result === "odd"
    readonly property string file: (found.file || subject).split("/").pop()

    color: Shade.of("#0f0e1c")
    focus: true
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: root.done()
    Keys.onUpPressed: scroll.step(false)
    Keys.onDownPressed: scroll.step(true)
    Component.onCompleted: Qt.callLater(() => close.forceActiveFocus()) // the harmless button

    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 18 * root.big; width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.25; textFormat: Text.PlainText }

    readonly property string heading: ({
        looking: L.t("Looking for malware"), known: L.t("This looks like malware"), odd: L.t("This looks unusual"),
        none: found.looked === 0 ? L.t("There are no programs in there") : L.t("Nothing known was found")
    })[found.result] || L.t("It could not be checked")
    readonly property string what: ({
        looking: L.t("Compares it with a list of known malware, on this PC. Nothing is sent anywhere."),
        known: L.t("%1 matches \"%2\" on a list of known malware.", file, found.name) + " " + (({
            steals: L.t("That kind steals passwords and logins."), locks: L.t("That kind locks your files and asks for money."),
            mines: L.t("That kind uses your PC to earn money for someone else."), controls: L.t("That kind lets someone else control your PC.")
        })[found.kind] || L.t("That kind does harm.")),
        odd: L.t("%1 looks like \"%2\". That can be a tool for experts or a program that hides how it works, but sometimes it is malware.", file, found.name),
        none: found.looked === 0 ? L.t("Only programs are compared with the list of known malware.") : L.t("Files compared with the list: %1. New malware is on no list at first, so only open what you trust.", found.looked || 0),
        nolist: L.t("The list of known malware is not here yet. It comes by itself when this PC is on the internet.")
    })[found.result] || L.t("That did not work.")
    readonly property string advice: trashed ? L.t("It is in the trash now.") : !bad ? "" : found.result === "odd" ? L.t("Only open it when you know where it comes from.")
        : (opening ? L.t("It was not opened.") + " " : "") + L.t("Best is to delete it, and to get the program from the people who make it.")

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 18
            Rectangle {
                width: 64; height: 64; radius: 32; visible: root.found.result !== "looking"
                color: root.found.result === "known" ? Shade.of("#93000a") : root.found.result === "odd" ? Shade.of("#5c4300") : Shade.of("#1b1930")
                Text { anchors.centerIn: parent; text: root.bad ? "!" : root.found.result === "none" ? "0" : "?"; color: Shade.of("#ffffff"); font.pixelSize: 34; font.weight: Font.Bold }
            }
            Text { text: root.heading; color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
            Body { text: root.what }
            Body { text: L.t("Found in %1 of %2 files.", root.found.found || 0, root.found.looked || 0); visible: root.bad && (root.found.found || 0) > 1 }
            Body { text: L.t("There was too much in there to look at everything."); visible: root.found.more === true }
            Body { text: root.advice; visible: text !== ""; color: Shade.of("#ffffff") }
            Body {
                visible: root.told && root.bad
                text: (root.opening ? L.t("The list is sometimes wrong. If you open it, it runs in a closed box and cannot see your files. But it can use the internet, and it sees what you type into it.") + "\n\n" : "")
                    + L.t("The rule that found it is %1, by %2.", root.found.rule || "", root.found.author || "?")
            }
        }
    }
    Text {
        anchors { left: parent.left; right: buttons.left; verticalCenter: buttons.verticalCenter; leftMargin: 40; rightMargin: 20 }
        text: root.problem; visible: text !== ""; color: Shade.of("#ffb4ab"); font.pixelSize: 16 * root.big; wrapMode: Text.WordWrap
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        spacing: 14
        // Known malware opens only after two clicks: first the reasons, then this.
        PushButton { big: root.big; visible: root.bad && root.opening && !root.trashed && (root.told || root.found.result === "odd"); text: L.t("Open anyway"); onClicked: root.openAnyway() }
        PushButton { big: root.big; visible: root.bad && !root.told && !root.trashed; text: L.t("Show more"); onClicked: { scroll.atEnd = true; root.told = true; close.forceActiveFocus() } }
        PushButton { big: root.big; visible: root.bad && !root.trashed; text: L.t("Move to the trash"); onClicked: root.trash() }
        PushButton { id: close; big: root.big; strong: true; text: root.bad && root.opening && !root.trashed ? L.t("Do not open") : L.t("Close"); onClicked: root.done() }
    }
}
