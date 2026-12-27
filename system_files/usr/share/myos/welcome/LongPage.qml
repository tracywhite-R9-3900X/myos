// For what can be longer than the window. A bar shows that there is more, and the line the keyboard is on stays in sight.
// Its one child is a column, as wide as "room".
import QtQuick
import "shades.js" as Shade

Flickable {
    id: root
    readonly property real room: width - 14 // the rest is for the bar
    readonly property bool more: contentHeight > height + 1
    readonly property Item column: contentItem.children.length > 0 ? contentItem.children[0] : null
    readonly property Item now: Window.activeFocusItem
    property Item grid // a table in the column: then its fields count, not the whole table
    contentHeight: column ? column.height : 0
    clip: more; interactive: more; boundsBehavior: Flickable.StopAtBounds
    onNowChanged: {
        let line = now
        while (line && line.parent !== column && (!grid || line.parent !== grid)) line = line.parent // ends with nothing for a button outside
        show(line)
    }
    function show(line) {
        if (!line || !more) return
        const top = line.mapToItem(contentItem, 0, 0).y, end = top + line.height
        if (top < contentY) contentY = end < height ? 0 : top - 20 // the heading above it comes back too
        else if (end > contentY + height) contentY = Math.max(0, Math.min(contentHeight - height, end + 20 - height, top - 20)) // its beginning counts most
    }
    // For pages with only text in it: the arrow keys up and down
    function step(down) { if (more) contentY = Math.max(0, Math.min(contentHeight - height, contentY + (down ? 80 : -80))) }
    property bool atEnd: false // show the end when something new appears there
    function follow() { if (atEnd && contentHeight > height) contentY = contentHeight - height }
    onContentHeightChanged: Qt.callLater(follow)
    onMoreChanged: if (!more) contentY = 0
    Rectangle {
        parent: root
        visible: root.more; anchors.right: parent.right; width: 5; radius: 2.5; color: Shade.of("#8a85a3")
        height: Math.max(30, root.height * root.height / Math.max(1, root.contentHeight))
        y: Math.max(0, Math.min(1, root.contentY / Math.max(1, root.contentHeight - root.height))) * (root.height - height)
    }
}
