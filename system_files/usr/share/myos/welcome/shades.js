// The colours of these pages. They are written down for the dark look. When the desktop is light, every colour is
// swapped for its light partner. Each pair is as easy to read as the dark one: tests/check-shades.js counts it.
// /usr/libexec/myos/welcome says which one it is.
.pragma library
.import Quickshell as Shell
const light = {
    // behind everything, a card, the same under the mouse, a card that stands out, chosen, the empty part of a bar
    "#0f0e1c": "#f5f2fd", "#1b1930": "#ffffff", "#25223f": "#e9e4f8", "#2a2350": "#e3dbff", "#2f2a52": "#ddd4f8",
    "#302c4f": "#e0d9f4", "#403b66": "#cfc4f5", "#3b3852": "#cdc6e2", "#57527a": "#a9a2c4",
    // texts: titles, normal, hints. The first one is also the ring around what the keyboard is on
    "#ffffff": "#1a1730", "#e7e3f5": "#2a2545", "#dcd7ec": "#363150", "#c9c4dd": "#4a4563", "#a7a2bd": "#625d7a", "#8a85a3": "#767090",
    // our violet, under the mouse, the text on it, chosen text in a field
    "#bba8ff": "#6a4bd8", "#d2c4ff": "#573abf", "#21124d": "#ffffff", "#6750d0": "#cbbdff",
    // trouble, a star, the round signs behind ! and ?
    "#ffb4ab": "#b3261e", "#ffcf70": "#8a5a00", "#93000a": "#ffd9d4", "#5c4300": "#ffe08a"
}
let on = null
function of(colour) {
    if (on === null) on = Shell.Quickshell.env("MYOS_LIGHT") === "1"
    return on ? light[colour] || colour : colour
}
