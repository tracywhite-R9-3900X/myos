// Does what people choose in Emoji.qml, with /usr/libexec/myos/emoji.
import QtQuick
import Quickshell
import Quickshell.Io

Emoji {
    id: view
    readonly property string helper: "/usr/libexec/myos/emoji"
    property int before: 0 // the window where someone was typing
    onPick: emoji => { Quickshell.execDetached([helper, "pick", emoji, String(before)]); done() }
    onChooseTone: chosen => { tone = chosen; Quickshell.execDetached([helper, "tone", String(chosen)]) }
    Process {
        running: true
        command: [view.helper, "list"]
        stdout: StdioCollector { onStreamFinished: { try { const all = JSON.parse(text); view.before = all.window; view.tone = all.tone; view.recent = all.recent; view.group = all.recent.length > 0 ? 0 : 1; view.groups = all.groups } catch (e) { console.warn("No list of emoji:", e) } } }
    }
}
