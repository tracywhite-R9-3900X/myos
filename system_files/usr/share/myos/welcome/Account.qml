// "Password, time zone and keyboard". Only what people see: AccountShell.qml does the work.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard

Rectangle {
    id: root
    property string step: "start" // start, password, zone, keyboard, try, working, done
    property string zone // Europe/Lisbon
    property var zones: [] // [[Europe/Lisbon, Lisbon, Portugal, 10:14, other words], ...], from my-account.py
    property string keyboard // pt: or us:intl
    property var keyboards: [] // [["us:intl", its name, "", "", other words], ...]
    property bool two: false // English stays too, because the chosen one has no Latin letters
    property string problem
    property real big: 1
    signal change(string old, string fresh)
    signal choose(string zone)
    signal pick(string keyboard)
    signal done

    readonly property bool listing: step === "zone" || step === "keyboard"
    readonly property var all: step === "keyboard" ? keyboards : zones
    readonly property string chosen: step === "keyboard" ? keyboard : zone
    function take(one) { if (one) { if (step === "keyboard") pick(one[0]); else choose(one[0]) } }
    readonly property var typing: keyboards.find(one => one[0] === keyboard) || null
    readonly property var here: zones.find(one => one[0] === zone) || null
    function plain(text) { return text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") } // "sao paulo" finds "São Paulo"
    readonly property var known: all.map(one => [one, " " + plain(one[1]).replace(/[()]/g, " "), " " + plain(one[2] + " " + one[4]).replace(/[()]/g, " ")])
    readonly property var shown: {
        const words = plain(search.text).split(/\s+/).filter(word => word)
        if (!words.length) return all
        const first = [], names = [], rest = [] // what starts with it comes first: "portug" is Portuguese, and not Esperanto (Portugal)
        for (const [one, city, more] of known) {
            if (words.every(word => city.includes(" " + word))) (city.startsWith(" " + words[0]) ? first : names).push(one)
            else if (words.every(word => city.includes(" " + word) || more.includes(" " + word))) rest.push(one)
        }
        // The shortest name is the plain one: "engl us" is English (US), and not English (Mali, US, intl.).
        const found = first.concat(names), length = one => one[1].length
        const plainest = found.reduce((best, one) => length(one) < length(best) ? one : best, found[0])
        return found.length ? [plainest].concat(found.filter(one => one !== plainest), rest) : rest
    }
    onShownChanged: { list.currentIndex = 0; list.positionViewAtBeginning() }

    color: "#0f0e1c"
    focus: true
    onStepChanged: {
        problem = ""; root.forceActiveFocus()
        if (step !== "working" && !wrong) { now.text = ""; fresh.text = ""; again.text = "" }
        if (step === "password") now.take()
        if (step === "try") { trial.text = ""; trial.forceActiveFocus() }
    }
    // Not in onStepChanged: there, the list is still the one from before.
    onListingChanged: if (listing) Qt.callLater(() => { search.text = ""; search.forceActiveFocus(); list.currentIndex = Math.max(0, all.findIndex(one => one[0] === chosen)); list.positionViewAtIndex(list.currentIndex, ListView.Center) })
    onProblemChanged: if (problem && step === "password") now.take()
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: if (step === "start" || step === "done") root.done(); else if (step !== "working") root.step = step === "try" ? "keyboard" : "start"
    // It was not changed. Only what has to be typed again is gone: one typo must not cost all three.
    property bool wrong: false
    function refuse(text, newOne) {
        wrong = true; step = "password"; wrong = false
        if (newOne) { fresh.text = ""; again.text = "" } else now.text = ""
        problem = text
        if (newOne) fresh.take()
    }
    function send() {
        if (!now.text || !fresh.text) return
        if (fresh.text !== again.text) { problem = ""; problem = L.t("The two new ones are not the same. Type them again."); fresh.text = ""; again.text = ""; fresh.take(); return }
        root.change(now.text, fresh.text)
    }

    component Title: Text { color: "#ffffff"; font.pixelSize: 30 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText }
    component Body: Text { color: "#c9c4dd"; font.pixelSize: 17 * root.big; width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.2; textFormat: Text.PlainText }
    component Choice: Rectangle {
        id: choice
        property string title
        property string text
        signal clicked
        width: parent.width; height: words.height + 28; radius: 14
        color: area.containsMouse || activeFocus ? "#25223f" : "#1b1930"
        border.width: activeFocus ? 3 : 1; border.color: activeFocus ? "#ffffff" : "#3b3852"
        activeFocusOnTab: visible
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
            Text { text: choice.text; color: "#c9c4dd"; font.pixelSize: 15 * root.big; width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText }
        }
    }
    component Secret: Column {
        id: secret
        property string title
        property alias text: input.text
        signal enter
        function take() { input.forceActiveFocus() }
        width: Math.min(440 * root.big, parent.width); spacing: 6
        Text { text: secret.title; color: "#ffffff"; font.pixelSize: 16 * root.big; width: parent.width; wrapMode: Text.WordWrap }
        Rectangle {
            width: parent.width; height: 44 * root.big; radius: height / 2; color: "#1b1930"; border.width: input.activeFocus ? 2 : 1; border.color: input.activeFocus ? "#bba8ff" : "#8a85a3"
            TextInput {
                id: input
                anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                activeFocusOnTab: visible
                verticalAlignment: TextInput.AlignVCenter; clip: true; maximumLength: 200; selectByMouse: true
                echoMode: open.on ? TextInput.Normal : TextInput.Password; inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                color: "#ffffff"; selectionColor: "#6750d0"; font.pixelSize: 17 * root.big
                Accessible.role: Accessible.EditableText; Accessible.name: secret.title; Accessible.passwordEdit: true
                Keys.onReturnPressed: secret.enter()
                Keys.onEnterPressed: secret.enter()
            }
        }
    }

    LongPage {
        id: scroll
        visible: !root.listing
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 14
            Title { visible: root.step === "start"; text: L.t("Password, time zone and keyboard") }
            Choice { visible: root.step === "start"; title: L.t("Change your password"); text: L.t("The one for logging in, unlocking the screen and changing the system."); onClicked: root.step = "password" }
            Choice {
                visible: root.step === "start"; title: L.t("Time zone")
                text: root.here ? L.t("%1. It is %2 there.", root.here[1] + (root.here[2] ? ", " + root.here[2] : ""), root.here[3]) : root.zone
                onClicked: root.step = "zone"
            }
            Choice { visible: root.step === "start" && root.keyboards.length > 0; title: L.t("Keyboard"); text: root.typing ? root.typing[1] : root.keyboard; onClicked: root.step = "keyboard" }

            Title { visible: root.step === "password" || root.step === "working"; text: L.t("Change your password") }
            Body { visible: root.step === "password"; color: root.problem ? "#ffb4ab" : "#c9c4dd"; text: root.problem || L.t("At least 8 characters. A few words in a row are easy to remember and hard to guess.") }
            Body { visible: root.step === "working"; text: L.t("One moment...") }
            Secret { id: now; visible: root.step === "password"; title: L.t("The one you have now"); onEnter: fresh.take() }
            Secret { id: fresh; visible: root.step === "password"; title: L.t("The new one"); onEnter: again.take() }
            Secret { id: again; visible: root.step === "password"; title: L.t("The new one again"); onEnter: root.send() }
            Toggle { id: open; visible: root.step === "password"; big: root.big; width: Math.min(440 * root.big, parent.width); title: L.t("Show what I type"); text: ""; onToggled: value => on = value }

            Title { visible: root.step === "try"; text: root.typing ? root.typing[1] : "" }
            Body { visible: root.step === "try"; text: L.t("Try it here. Also the keys you use for a password, and letters with accents. If they are wrong, go back and pick another one.") }
            Body { visible: root.step === "try" && root.two; color: "#ffffff"; text: L.t("It has no letters from A to Z, and passwords and addresses need them. So English stays too. You change between the two with a click on the letters at the top right, or with the Windows key, Shift and Space together.") }
            Rectangle {
                visible: root.step === "try"
                width: Math.min(440 * root.big, parent.width); height: 44 * root.big; radius: height / 2; color: "#1b1930"; border.width: trial.activeFocus ? 2 : 1; border.color: trial.activeFocus ? "#bba8ff" : "#8a85a3"
                TextInput {
                    id: trial
                    anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                    activeFocusOnTab: visible
                    verticalAlignment: TextInput.AlignVCenter; clip: true; maximumLength: 200; selectByMouse: true
                    color: "#ffffff"; selectionColor: "#6750d0"; font.pixelSize: 17 * root.big
                    Accessible.role: Accessible.EditableText; Accessible.name: L.t("Keyboard")
                    Keys.onReturnPressed: root.step = "start"
                    Keys.onEnterPressed: root.step = "start"
                }
            }

            Title { visible: root.step === "done"; text: L.t("Your password is changed") }
            Body { visible: root.step === "done"; text: L.t("Use the new one from now on.") }
        }
    }
    Item {
        id: places
        visible: root.listing
        readonly property string hint: root.step === "keyboard" ? L.t("Search a language or country") : L.t("Search a city or country")
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; bottomMargin: 16 }
        Title { id: heading; text: root.step === "keyboard" ? L.t("Which keyboard do you have?") : L.t("Which big city is near you?") }
        Rectangle {
            id: line
            anchors { left: parent.left; right: parent.right; top: heading.bottom; topMargin: 14 }
            height: 44 * root.big; radius: height / 2; color: "#1b1930"; border.width: search.activeFocus ? 2 : 1; border.color: search.activeFocus ? "#bba8ff" : "#8a85a3"
            TextInput {
                id: search
                anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                activeFocusOnTab: visible
                verticalAlignment: TextInput.AlignVCenter; clip: true; maximumLength: 60; selectByMouse: true
                color: "#ffffff"; selectionColor: "#6750d0"; font.pixelSize: 17 * root.big
                Accessible.role: Accessible.EditableText; Accessible.name: places.hint
                Keys.onDownPressed: list.incrementCurrentIndex()
                Keys.onUpPressed: list.decrementCurrentIndex()
                Keys.onReturnPressed: root.take(root.shown[list.currentIndex])
                Keys.onEnterPressed: root.take(root.shown[list.currentIndex])
                Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: !search.text; text: places.hint; color: "#a7a2bd"; font: search.font }
            }
        }
        Body { anchors { top: line.bottom; topMargin: 14 } visible: root.problem !== "" || root.shown.length === 0; color: root.problem ? "#ffb4ab" : "#c9c4dd"; text: root.problem || (root.step === "keyboard" ? L.t("Not found. Try the language, or the country.") : L.t("Not found. Try a bigger city, or the country.")) }
        ListView {
            id: list
            anchors { left: parent.left; right: parent.right; top: line.bottom; bottom: parent.bottom; topMargin: root.problem ? 50 * root.big : 12 }
            clip: true; boundsBehavior: Flickable.StopAtBounds; model: root.shown; spacing: 2; highlightMoveDuration: 0
            delegate: Rectangle {
                id: place
                required property var modelData
                required property int index
                width: ListView.view.width; height: 44 * root.big; radius: 12
                color: ListView.isCurrentItem ? "#2f2a52" : over.containsMouse ? "#25223f" : "transparent"
                Accessible.role: Accessible.ListItem; Accessible.name: modelData.slice(1, 4).filter(word => word).join(", "); Accessible.onPressAction: root.take(modelData)
                Row {
                    anchors { left: parent.left; leftMargin: 16; right: clock.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 12
                    Text { id: city; text: place.modelData[1]; color: "#ffffff"; font.pixelSize: 17 * root.big; font.weight: Font.DemiBold; textFormat: Text.PlainText }
                    Text { anchors.baseline: city.baseline; width: Math.max(0, parent.width - city.width - 12); elide: Text.ElideRight; text: place.modelData[2]; color: "#c9c4dd"; font.pixelSize: 15 * root.big; textFormat: Text.PlainText }
                }
                Text { id: clock; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } text: place.modelData[3]; color: "#c9c4dd"; font.pixelSize: 16 * root.big }
                MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.take(place.modelData) }
            }
        }
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        spacing: 14
        PushButton { visible: root.step === "password" || root.step === "try" || root.listing; big: root.big; text: L.t("Back"); onClicked: root.step = root.step === "try" ? "keyboard" : "start" }
        PushButton { visible: root.step === "try"; big: root.big; strong: true; text: L.t("It is right"); onClicked: root.step = "start" }
        PushButton { visible: root.step === "password"; big: root.big; strong: true; opacity: now.text && fresh.text && again.text ? 1 : 0.4; text: L.t("Change it"); onClicked: root.send() }
        PushButton { visible: root.step === "start" || root.step === "done"; big: root.big; text: L.t("Close"); onClicked: root.done() }
    }
}
