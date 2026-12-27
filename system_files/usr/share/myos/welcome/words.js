// The texts of these pages in the language of the desktop. The English text is the key. What has no translation stays English.
// The lists are in /usr/share/myos/words. /usr/libexec/myos/welcome passes the right one on.
.pragma library
.import Quickshell as Shell
let list = null
function t(text, ...parts) {
    if (list === null) { try { list = JSON.parse(Shell.Quickshell.env("MYOS_WORDS") || "{}") } catch (e) { list = {} } }
    return (list[text] || text).replace(/%(\d)/g, (all, n) => parts[n - 1] ?? all)
}
