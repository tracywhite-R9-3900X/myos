// "Arch box": programs from the AUR, each in a closed box. Only what people see.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property var info: null // {set, room, now: {step, name, part, end: {what, result, text, title, plan}}, apps: [{name, title, version, when, about, icon, arch, terminal}]}
    property real big: 1
    property string throwing // this one, asked for once
    property bool emptying: false
    property bool asked: false // to put one in a box although something speaks against it
    property bool closed: false // the card about the last one that was looked at
    readonly property var now: info ? info.now : null
    readonly property bool busy: now !== null && now.step > 0
    readonly property var end: now && !busy && now.end ? now.end : null
    readonly property var plan: end && end.result === "looked" && !closed ? end.plan : null
    signal setUp
    signal look(string name)
    signal add(string name)
    signal open(string name)
    signal remove(string name)
    signal removeAll
    signal stop
    signal openWeb
    signal done
    onBusyChanged: { asked = false; if (busy) closed = false }
    onInfoChanged: Qt.callLater(() => { const now = root.Window.activeFocusItem; if (!now || !now.visible) root.forceActiveFocus() })

    color: Shade.of("#0f0e1c")
    focus: true
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: root.done()

    function day(seconds) { return new Date(seconds * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat) }
    // What speaks against it: ["stop" or "ask", what, ..., for which part]. The names are those of share/myos/arch_rules.py and arch-box.py.
    function why(one) {
        const [, what, a, b] = one
        switch (what) {
        case "nobody": return L.t("Nobody looks after this recipe any more. In 2026, attackers took over recipes like that.")
        case "other": return L.t("Someone else looks after it now: %2, not %1. That can be all right, but it is also how attackers get in.", a, b)
        case "new-hands": return L.t("Someone who never worked on it before started to change it %1 days ago. That can be all right, but it is also how attackers get in.", a)
        case "too-new": return L.t("It is less than two weeks old. By then, most attacks have been noticed. Try again in %1 days.", a)
        case "secrets": return L.t("The file %1 goes to where logins and keys are kept (%2).", a, b)
        case "straight": return L.t("The file %1 runs something straight from the internet.", a)
        case "hidden": return L.t("The file %1 hides what it does.", a)
        case "deep": return L.t("The file %1 changes things deep inside a system (%2).", a, b)
        case "new-fetchers": return L.t("This version suddenly gets more programs from %1. The attack of June 2026 looked exactly like that.", a)
        case "broken": return L.t("Its recipe does not work.")
        case "too-many": return L.t("It needs too many other recipes.")
        case "missing": return L.t("It needs %1, and nobody has that.", a)
        case "old": return L.t("People reported that this recipe is out of date.")
        case "few": return L.t("Hardly anyone uses it. It has %1 votes.", a)
        case "new-servers": return L.t("This version also downloads from: %1", a)
        case "fetchers": return L.t("It gets more programs from %1 while it is built, and nobody looks at those.", a)
        case "own-downloads": return L.t("It downloads things while it is built, and nobody notices when those are swapped.")
        case "newest-code": return L.t("It always takes the newest code. Nobody had two weeks to look at that.")
        case "unchecked": return L.t("Nobody would notice if the files from %1 were swapped.", a)
        }
        return what
    }
    readonly property var steps: ["", L.t("Getting a small Arch. Only once, about 1 GB."), L.t("Reading the recipe"), L.t("Downloading what it needs"), L.t("Building it, without internet"), L.t("Looking for known malware"), L.t("Putting it in its box")]

    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 17 * root.big; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2; textFormat: Text.PlainText }
    component Heading: Text { color: Shade.of("#ffffff"); font.pixelSize: 20 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText }
    component Panel: Rectangle {
        default property alias inside: column.data
        width: parent.width; height: column.height + 36; radius: 14; color: Shade.of("#1b1930")
        Column { id: column; anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 } spacing: 10 }
    }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 14
            Text { text: L.t("Arch box"); color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold }
            Body { visible: root.plan === null; text: L.t("For programs that only the AUR has. Anyone can upload there, and nobody checks it first. So look in the app store before you look here.") }
            Body { visible: root.plan === null; text: L.t("Each program gets a closed box. It can use the internet, its own windows, sound and the microphone, and the folder \"Arch files\". It cannot see your files, passwords or other programs.") }

            Panel {
                visible: root.info !== null && !root.info.set && !root.busy
                Heading { text: L.t("Set it up first") }
                Body { text: L.t("This gets a small Arch Linux that lives inside your system: about 1 GB to download, 4 GB on the drive. You can throw it away again on this page.") }
                PushButton { big: root.big; strong: true; text: L.t("Set it up"); onClicked: root.setUp() }
            }
            Panel {
                visible: root.busy
                color: Shade.of("#2a2350")
                Heading { text: root.busy && root.now.name ? L.t("Working on %1", root.now.name) : L.t("Working on it") }
                Body { text: root.busy ? root.steps[root.now.step] + (root.now.part && root.now.part !== root.now.name ? " (" + root.now.part + ")" : "") : "" }
                Row {
                    spacing: 6
                    Repeater { model: 6; Rectangle { required property int index; width: 44; height: 6; radius: 3; color: root.busy && index < root.now.step ? Shade.of("#bba8ff") : Shade.of("#57527a") } }
                }
                Body { font.pixelSize: 15 * root.big; text: L.t("This can take a few minutes. You can close this window, a message tells you when it is ready.") }
                PushButton { big: root.big; text: L.t("Stop"); onClicked: root.stop() }
            }
            Panel {
                visible: root.end !== null && root.end.result === "added"
                Heading { text: root.end ? L.t("%1 is ready", root.end.title || root.end.name) : "" }
                Body { text: L.t("You find it in the app menu.") }
                PushButton { big: root.big; strong: true; text: L.t("Open"); onClicked: root.open(root.end.name) }
            }
            Panel {
                visible: root.end !== null && root.end.result === "stopped"
                Heading { text: root.end && root.end.name ? L.t("%1 was not installed", root.end.name) : L.t("That did not work.") }
                Body { text: root.end && root.end.text ? root.end.text : "" }
            }

            Column {
                visible: root.info !== null && root.info.set && !root.busy && root.plan === null
                width: parent.width; spacing: 10
                Heading { text: L.t("What is it called?") }
                Row {
                    spacing: 12; width: parent.width
                    Rectangle {
                        width: Math.min(420 * root.big, parent.width - ask.width - 12); height: 46 * root.big; radius: height / 2; color: Shade.of("#1b1930"); border.width: input.activeFocus ? 2 : 1; border.color: input.activeFocus ? Shade.of("#bba8ff") : Shade.of("#8a85a3")
                        TextInput {
                            id: input
                            anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                            activeFocusOnTab: visible
                            verticalAlignment: TextInput.AlignVCenter; clip: true; maximumLength: 100; selectByMouse: true
                            inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                            color: Shade.of("#ffffff"); selectionColor: Shade.of("#6750d0"); font.pixelSize: 17 * root.big
                            Accessible.role: Accessible.EditableText; Accessible.name: L.t("Its exact name in the AUR")
                            Keys.onReturnPressed: ask.clicked()
                            Keys.onEnterPressed: ask.clicked()
                            Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: !input.text; text: L.t("Its exact name in the AUR"); color: Shade.of("#a7a2bd"); font: input.font; elide: Text.ElideRight }
                        }
                    }
                    PushButton { id: ask; big: root.big; strong: true; text: L.t("Look at it"); enabled: input.text.trim() !== ""; onClicked: if (enabled) root.look(input.text.trim()) }
                }
                Body { font.pixelSize: 15 * root.big; text: L.t("Only the exact name works. Names that are almost right are a trick to get you to install something else.") }
                PushButton { big: root.big; text: L.t("Find names on the website of the AUR"); onClicked: root.openWeb() }
            }

            Panel {
                id: card
                visible: root.plan !== null
                readonly property var plan: root.plan || ({})
                readonly property string result: plan.result || ""
                readonly property bool good: result === "nothing" || result === "ask"
                Heading { text: (card.plan.name || "") + (card.plan.version ? "  " + card.plan.version : "") }
                Body { visible: !!card.plan.about; color: Shade.of("#ffffff"); text: card.plan.about || "" }
                Body { visible: text !== ""; text: card.result === "unknown" ? L.t("There is no program with exactly this name.") : card.result === "no-name" ? L.t("This cannot be a name in the AUR. They have small letters, numbers and - in them.") : card.plan.arch ? L.t("This one comes from Arch itself, not from the AUR. Their own people build and sign it. It gets a box all the same.") : "" }
                Body {
                    visible: card.good && !card.plan.arch
                    text: L.t("Recipe by %1, %2 votes. This version is from %3.", card.plan.maintainer || "?", card.plan.votes || 0, card.plan.when ? root.day(card.plan.when) : "?")
                        + (card.plan.servers && card.plan.servers.length > 0 ? "\n" + L.t("It downloads from: %1", card.plan.servers.join(", ")) : "")
                }
                Body { visible: card.good && !!card.plan.newer && !card.plan.same; text: L.t("There is a newer version, %1. It is not two weeks old yet, so you get the one before.", card.plan.newer || "") }
                Repeater {
                    model: card.plan.found || []
                    Rectangle {
                        id: line
                        required property var modelData
                        readonly property bool stops: modelData[0] === "stop"
                        width: parent.width; height: reason.height + 20; radius: 10; color: Shade.of("#0f0e1c")
                        Rectangle { width: 5; height: parent.height - 16; radius: 2.5; anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter } color: line.stops ? Shade.of("#ffb4ab") : Shade.of("#ffcf70") }
                        Body {
                            id: reason
                            anchors { left: parent.left; right: parent.right; leftMargin: 24; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            width: undefined; font.pixelSize: 16 * root.big; color: line.stops ? Shade.of("#ffb4ab") : Shade.of("#ffcf70")
                            readonly property string of: line.modelData[line.modelData.length - 1]
                            text: (of ? of + ": " : "") + root.why(line.modelData)
                        }
                    }
                }
                Heading { visible: text !== ""; font.pixelSize: 18 * root.big; text: card.plan.same ? L.t("You have this version already.") : card.result === "stop" ? L.t("It is not installed.") : card.result === "ask" ? L.t("Do you want it all the same?") : card.result === "nothing" ? L.t("Nothing known was found.") : "" }
                Body { visible: card.good && !card.plan.same; text: card.result === "nothing" ? L.t("That is no promise. What protects you is the box.") : L.t("What protects you is the box.") }
                Row {
                    visible: card.good && !card.plan.same; spacing: 12
                    PushButton { big: root.big; strong: card.result === "nothing"; text: root.asked ? L.t("Yes, I read it") : card.plan.installed ? L.t("Use this version") : L.t("Put it in a box"); onClicked: if (card.result === "ask" && !root.asked) root.asked = true; else root.add(card.plan.name) }
                    PushButton { big: root.big; text: L.t("Not now"); onClicked: root.closed = true }
                }
                PushButton { visible: !card.good || !!card.plan.same; big: root.big; text: L.t("Back"); onClicked: root.closed = true }
            }

            Heading { visible: root.plan === null && root.info !== null && root.info.apps.length > 0; text: L.t("Your boxes") }
            Repeater {
                model: root.info && root.plan === null ? root.info.apps : []
                Rectangle {
                    id: app
                    required property var modelData
                    readonly property bool asking: root.throwing === modelData.name
                    width: parent.width; height: Math.max(about.height, acts.height) + 28; radius: 14; color: Shade.of("#1b1930")
                    Image { id: picture; visible: modelData.icon.startsWith("/"); anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter } width: 44; height: 44; sourceSize: Qt.size(88, 88); source: visible ? "file://" + modelData.icon : "" }
                    Column {
                        id: about
                        anchors { left: picture.visible ? picture.right : parent.left; right: acts.left; leftMargin: 18; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Heading { font.pixelSize: 18 * root.big; text: app.modelData.title }
                        Body { font.pixelSize: 15 * root.big; text: app.asking ? L.t("Everything it saved goes too. Only the folder \"Arch files\" stays.") : L.t("Version %1 of %2", app.modelData.version, root.day(app.modelData.when)) }
                    }
                    Row {
                        id: acts
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        spacing: 10
                        PushButton { visible: !app.asking; big: root.big; text: L.t("Open"); Accessible.name: text + " " + app.modelData.title; onClicked: root.open(app.modelData.name) }
                        PushButton { visible: !app.asking; enabled: !root.busy; big: root.big; text: L.t("Newer?"); Accessible.name: text + " " + app.modelData.title; onClicked: root.look(app.modelData.name) }
                        PushButton { visible: !app.asking; enabled: !root.busy; big: root.big; text: L.t("Throw away"); Accessible.name: text + " " + app.modelData.title; onClicked: { root.throwing = app.modelData.name; keep.forceActiveFocus() } }
                        PushButton { id: keep; visible: app.asking; big: root.big; text: L.t("Keep it"); onClicked: root.throwing = "" }
                        PushButton { visible: app.asking; big: root.big; text: L.t("Throw away"); onClicked: { root.throwing = ""; root.remove(app.modelData.name) } }
                    }
                }
            }
            Row {
                visible: root.info !== null && root.info.set && !root.busy && root.plan === null; spacing: 12
                PushButton { visible: !root.emptying; big: root.big; text: L.t("Throw everything here away"); onClicked: { root.emptying = true; not.forceActiveFocus() } }
                PushButton { id: not; visible: root.emptying; big: root.big; text: L.t("Not now"); onClicked: root.emptying = false }
                PushButton { visible: root.emptying; big: root.big; text: L.t("Yes, all boxes and the small Arch"); onClicked: { root.emptying = false; root.removeAll() } }
            }
        }
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        PushButton { big: root.big; text: L.t("Close"); onClicked: root.done() }
    }
}
