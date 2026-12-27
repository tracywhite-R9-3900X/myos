// Does what people choose in Look.qml, with /usr/libexec/myos/look. The example window is a real one, so it opens
// and closes exactly like all others.
import QtQuick
import "words.js" as L
import Quickshell
import Quickshell.Io
import "shades.js" as Shade

Look {
    id: view
    readonly property string helper: "/usr/libexec/myos/look"
    property var waiting: [] // one after the other, or an older value could win
    onChange: (what, value) => {
        problem = ""
        const said = value === true ? "on" : value === false ? "off" : String(value)
        waiting = waiting.filter(one => one[2] !== what).concat([["", "set", what, said]].map(one => [helper, one[1], one[2], one[3]]))
        next()
    }
    onReset: { problem = ""; waiting = [[helper, "reset"]]; next() }
    onTryIt: { sample.restart() }
    function next() {
        if (act.running || waiting.length === 0) return
        act.command = waiting[0]; waiting = waiting.slice(1); act.running = true
    }
    Process {
        id: look
        running: true
        command: [view.helper, "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                // Not while someone is still choosing: that is newer than this answer.
                if (view.sliding !== "" || act.running || view.waiting.length > 0) return
                try { view.info = JSON.parse(text) } catch (e) { console.warn("Unknown how it looks:", e) }
            }
        }
    }
    Timer { id: again; interval: 900; onTriggered: look.running = true } // the desktop needs a moment to write its files
    Process {
        id: act
        onExited: code => {
            if (code !== 0) view.problem = L.t("That did not work.")
            else if (["open", "speed", "move", "corners", "frame", "glow"].includes(act.command[2])) sample.restart()
            if (view.waiting.length > 0) view.next(); else again.restart()
        }
    }
    // Open, stay for a moment, close.
    SequentialAnimation {
        id: sample
        ScriptAction { script: example.visible = false }
        PauseAnimation { duration: 350 }
        ScriptAction { script: example.visible = true }
        PauseAnimation { duration: 1900 }
        ScriptAction { script: example.visible = false }
    }
    readonly property var example: FloatingWindow {
        visible: false
        title: L.t("Example window")
        implicitWidth: 440; implicitHeight: 260
        minimumSize: Qt.size(440, 260); maximumSize: Qt.size(440, 260)
        color: Shade.of("#1b1930")
        Text { anchors.centerIn: parent; text: L.t("This is an example."); color: Shade.of("#e7e3f5"); font.pixelSize: 20 }
    }
}
