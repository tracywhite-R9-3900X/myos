// The texts of these pages in the language of the desktop. The English text is the key. What has no translation stays English.
// The lists are in /usr/share/myos/words. /usr/libexec/myos/welcome passes the right one on.
.pragma library
.import Quickshell as Shell
let list = null
function t(text, ...parts) {
    if (list === null) { try { list = JSON.parse(Shell.Quickshell.env("MYOS_WORDS") || "{}") } catch (e) { list = {} } }
    return (list[text] || text).replace(/%(\d)/g, (all, n) => parts[n - 1] ?? all)
}

// How big something is, in the way of the country: 1.4 GB, 1,4 GB, and in French 1,4 Go.
function size(bytes) {
    const [one, unit] = bytes >= 1e12 ? [1e12, "TB"] : bytes >= 1e9 ? [1e9, "GB"] : [1e6, "MB"]
    if (bytes < 1e6) return t("less than 1 MB")
    const here = Qt.locale()
    return (bytes / one).toLocaleString(here, "f", bytes / one >= 10 || one === 1e6 ? 0 : 1) + " " + (here.name.startsWith("fr") ? unit.replace("B", "o") : unit)
}
