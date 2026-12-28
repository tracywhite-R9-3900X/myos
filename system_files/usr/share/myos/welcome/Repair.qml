// "Fix a problem": the usual repairs with one click each, and a list of what is open to close what hangs. Only what people see.
import QtQuick
import "words.js" as L
import "keys.js" as Keyboard
import "shades.js" as Shade

Rectangle {
    id: root
    property real big: 1
    property string earlier: "none" // the other version of the system on this PC: "none" | "older" | "newer"
    property var results: ({}) // what came out of each repair, such as {sound: {result: "played", outputs: [...]}}
    property string busy // the repair that is going on now
    property var windows: null // what is open, after someone asked for it: [{id, title}]
    signal repair(string what)
    signal use(string output)
    signal closeWindow(string id)
    signal openFile(string file)
    signal openPage(string page)
    signal openWeb(string address)
    signal menu(string section)
    signal done

    color: Shade.of("#0f0e1c")
    focus: true
    Keys.onPressed: event => Keyboard.step(root, root.Window.activeFocusItem, event)
    Keys.onEscapePressed: root.done()

    property bool empty // the desktop itself does not start: only what helps then
    property string last // what was asked for last. Its answer must not stay below the edge of the window
    onBusyChanged: if (busy) last = busy
    function said(what) { return results[what] ? results[what].result : "" }

    component Body: Text { color: Shade.of("#c9c4dd"); font.pixelSize: 16 * root.big; wrapMode: Text.WordWrap; lineHeight: 1.2 }
    component Problem: Rectangle {
        id: line
        property string what
        property string title
        property string text
        property string button: L.t("Repair")
        property string answer // what came out of it, instead of the text
        default property alias more: extra.data
        width: parent.width; height: inside.height + 28; radius: 14; color: Shade.of("#1b1930")
        onHeightChanged: if (root.last === what) Qt.callLater(() => scroll.show(line))
        Column {
            id: inside
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14; leftMargin: 18; rightMargin: 16 }
            spacing: 10
            Item {
                width: parent.width; height: Math.max(words.height, push.height)
                Column {
                    id: words
                    anchors { left: parent.left; right: push.left; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    spacing: 4
                    Text { text: line.title; color: Shade.of("#ffffff"); font.pixelSize: 18 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
                    Body { width: parent.width; text: line.answer || line.text; color: line.answer ? Shade.of("#ffffff") : Shade.of("#c9c4dd") }
                }
                PushButton {
                    id: push
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    big: root.big
                    text: root.busy === line.what ? L.t("Working on it...") : line.button
                    Accessible.name: text + ": " + line.title
                    Accessible.description: line.answer || line.text
                    opacity: root.busy === "" ? 1 : 0.4 // not "enabled": the keyboard would lose its place
                    onClicked: root.repair(line.what)
                }
            }
            Column { id: extra; width: parent.width; spacing: 6; visible: children.length > 0 }
        }
    }
    component Choice: Item { // one line in a list, with a button behind it
        id: choice
        property string text
        property string button
        signal chosen
        width: parent ? parent.width : 0; height: Math.max(name.height, pick.height) + 4
        Body { id: name; anchors { left: parent.left; right: pick.left; leftMargin: 10; rightMargin: 14; verticalCenter: parent.verticalCenter } text: choice.text; maximumLineCount: 2; elide: Text.ElideRight }
        PushButton { id: pick; anchors { right: parent.right; verticalCenter: parent.verticalCenter } big: root.big * 0.9; text: choice.button; Accessible.name: text + ": " + choice.text; opacity: root.busy === "" ? 1 : 0.4; onClicked: choice.chosen() }
    }

    LongPage {
        id: scroll
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: buttons.top; margins: 40; rightMargin: 26; bottomMargin: 16 }
        Column {
            width: scroll.room; spacing: 12
            Text { text: root.empty ? L.t("The bar and the menus do not start.") : L.t("What is wrong?"); color: Shade.of("#ffffff"); font.pixelSize: 30 * root.big; font.weight: Font.DemiBold; width: parent.width; wrapMode: Text.WordWrap }
            Body { visible: root.empty; width: parent.width; text: L.t("Try these, one after the other. Your files and apps are all still there.") }
            Problem {
                visible: !root.empty
                what: "windows"; title: L.t("Something hangs"); button: L.t("Show what is open")
                text: L.t("Closes a program that does not answer any more.")
                answer: root.windows === null ? "" : root.windows.length === 0 ? L.t("Nothing is open.") : L.t("What is not saved in a program is lost when you close it here.")
                Repeater {
                    model: root.windows || []
                    Choice { required property var modelData; text: modelData.title; button: L.t("Close it"); onChosen: root.closeWindow(modelData.id) }
                }
                Choice { visible: root.windows !== null; text: L.t("Steam, all games and all Windows programs"); button: L.t("Close all"); onChosen: root.repair("stuck") }
            }
            Problem {
                visible: !root.empty
                what: "sound"; title: L.t("No sound")
                text: L.t("Starts the sound again and plays a test.")
                answer: root.said("sound") === "none" ? L.t("This PC finds no speaker and no headphones. Check the cable, or connect them again.")
                    : root.said("sound") === "played" ? L.t("The test was played. If you heard nothing, choose where the sound should come out:") : ""
                Repeater {
                    model: root.said("sound") === "played" ? root.results.sound.outputs : []
                    Choice { required property var modelData; text: modelData.name; button: modelData.now ? L.t("Play again") : L.t("Use this"); onChosen: root.use(modelData.id) }
                }
            }
            Problem {
                visible: !root.empty
                what: "internet"; title: L.t("No internet")
                text: L.t("Gives Wi-Fi a new start and connects again. This can take a minute.")
                answer: ({
                    works: L.t("The internet works. If one page or app does not, the trouble is on its side."),
                    back: L.t("The internet is back."),
                    nohardware: L.t("No network cable is connected, and this PC finds no Wi-Fi. A Wi-Fi stick? Try another USB port."),
                    "switch": L.t("Wi-Fi is switched off with a switch or a key on this PC. Look for a key with an antenna or an airplane."),
                    choose: L.t("Wi-Fi works, but it is not connected."),
                    router: L.t("You are connected, but the internet does not answer. At home: restart your router. Pull its plug, wait 30 seconds, plug it in.")
                })[root.said("internet")] || ""
                Choice { visible: root.said("internet") === "choose"; text: L.t("The Wi-Fi networks around you"); button: L.t("Show"); onChosen: root.menu("network") }
                // The page with which Firefox itself finds this out. It is not encrypted, so the network can put its own page there.
                Choice { visible: root.said("internet") === "router"; text: L.t("In a hotel, a café or a train you may have to sign in on a web page first."); button: L.t("Open it"); onChosen: root.openWeb("http://detectportal.firefox.com/canonical.html") }
            }
            Problem {
                visible: !root.empty
                what: "bluetooth"; title: L.t("Bluetooth does not work")
                text: L.t("Gives it a new start. Headphones, mice and controllers disconnect for a moment.")
                answer: ({
                    ready: L.t("Bluetooth is on again."),
                    none: L.t("This PC finds no Bluetooth. A stick? Try another USB port."),
                    failed: L.t("Bluetooth is there but does not start. Restart the PC, then try again.")
                })[root.said("bluetooth")] || ""
                Choice { visible: root.said("bluetooth") === "ready"; text: L.t("The devices around you"); button: L.t("Show"); onChosen: root.menu("bluetooth") }
            }
            Problem {
                id: game
                readonly property var found: root.said("game") === "found" ? root.results.game.found : []
                readonly property var words: ({
                    driver: L.t("The driver for your NVIDIA card is not running. Get it with an update, then restart."),
                    driverkey: L.t("NVIDIA's own driver needs one more step before games are fast."),
                    driverbroken: L.t("NVIDIA's own driver does not start. Restart the PC once. Still the same? Go back to the version from before, at the end of this page."),
                    novulkan: L.t("Your graphics card does not know Vulkan. Nearly all games made for Windows need it, so they do not start."),
                    oldvulkan: L.t("Your graphics card is too old for new games made for Windows. Older games can work."),
                    part: L.t("A part of the graphics driver for apps is missing and could not be downloaded. Check your internet, then try again."),
                    partback: L.t("A part of the graphics driver for apps was missing. It is here now: start the game again."),
                    full: L.t("Your drive is almost full. Games need room to start."),
                    sticks: L.t("Your games are on a drive in the format of USB sticks. Games made for Windows cannot start from there. Move them in Steam: right-click the game, Properties, Installed files."),
                    asleep: L.t("Your drive with games is locked, because Windows only sleeps on it. Start Windows, hold the Shift key and click on Shut down.")
                })
                visible: !root.empty
                what: "game"; title: L.t("A game does not start"); button: L.t("Look for the reason")
                text: L.t("Checks the graphics card, its driver and your drives.")
                answer: root.said("game") === "none" ? L.t("There is no app for games here yet.")
                    : root.said("game") === "ready" ? L.t("Nothing is wrong with this PC. Close everything of Steam and start the game again. Still nothing? In Steam: right-click the game, Properties, Compatibility, and pick Proton Experimental.")
                    : found.map(one => words[one] || "").join("\n")
                Choice { visible: root.said("game") === "none"; text: L.t("Steam and more, with one click"); button: L.t("Games"); onChosen: root.openPage("games") }
                Choice { visible: game.found.includes("driverkey"); text: L.t("It takes two minutes."); button: L.t("Show"); onChosen: root.openPage("driver") }
                Choice { visible: game.found.includes("full"); text: L.t("What takes the room"); button: L.t("Make room"); onChosen: root.openPage("room") }
                Choice { visible: root.said("game") === "ready"; text: L.t("Steam, all games and all Windows programs"); button: L.t("Close all"); onChosen: root.repair("stuck") }
                Choice { visible: root.said("game") === "ready"; text: L.t("Some online games do not allow Linux. Others wrote down what works:"); button: L.t("Look it up"); onChosen: root.openWeb("https://www.protondb.com/") }
            }
            Problem {
                what: "bars"; title: root.empty ? L.t("Start them again") : L.t("The bar or the dock looks wrong")
                text: L.t("Puts the bar, the dock and their menus back as they came. Colours, wallpaper and your own apps in the dock stay.")
                answer: ({ done: L.t("They are back."), failed: root.empty ? L.t("That did not work.") : L.t("That did not work. Nothing was changed.") })[root.said("bars")] || ""
            }
            Problem {
                visible: root.earlier !== "none"
                what: "go-back"; title: L.t("It got worse with the last update")
                button: root.earlier === "newer" ? L.t("Use the newer one") : L.t("Go back")
                text: root.earlier === "newer" ? L.t("You are using the version before that update. This restarts the PC with the newer one again.")
                    : L.t("Restarts the PC with the version from before. Your files, apps and settings stay as they are.")
                answer: ({
                    password: L.t("Without your password nothing happens."),
                    failed: L.t("That did not work. Nothing was changed.")
                })[root.said("go-back")] || ""
            }
            Problem {
                what: "report"; title: L.t("Something else"); button: L.t("Make a report")
                text: L.t("Writes down what is going on in this PC, without your name or addresses. Nothing is sent. Show it to someone who can help.")
                answer: root.said("report") === "saved" ? L.t("The report is in your documents. Look through it before you share it.") : root.said("report") === "failed" ? L.t("Could not make the report.") : ""
                Choice { visible: root.said("report") === "saved"; text: "myos-problem-report.txt"; button: L.t("Open"); onChosen: root.openFile(root.results.report.file) }
                Choice { text: L.t("When nothing helps: put the system back to new and keep your files."); button: L.t("Fresh start"); onChosen: root.openPage("fresh") }
            }
        }
    }
    Row {
        id: buttons
        anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
        PushButton { big: root.big; text: L.t("Close"); onClicked: root.done() }
    }
}
