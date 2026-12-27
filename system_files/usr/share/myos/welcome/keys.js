.pragma library
// The arrow keys go through a page like Tab does, so everything works without a mouse.
function step(page, now, event) {
    const start = page.activeFocus || !now
    const on = [Qt.Key_Down, Qt.Key_Right].includes(event.key), back = [Qt.Key_Up, Qt.Key_Left].includes(event.key)
    if (!on && !back && !(start && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Tab].includes(event.key))) return
    const to = start ? page.nextItemInFocusChain(true) : now.nextItemInFocusChain(!back)
    if (to) to.forceActiveFocus(Qt.TabFocusReason)
    event.accepted = true
}
