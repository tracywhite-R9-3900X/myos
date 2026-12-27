// Finds a keyboard or a city by what people type: every word must begin one of its words. "sao paulo" finds "São Paulo".
// A line is [id, name, country, ..., other words for it]. The live window has a copy of this file: see live/install.sh.
.pragma library

function plain(text) { return " " + text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[()]/g, " ") }
function prepare(lines) { return lines.map(line => [line, plain(line[1]), plain(line[2] + " " + line[4])]) }
function search(prepared, typed) {
    const words = plain(typed).split(/\s+/).filter(word => word), here = (word, text) => text.includes(" " + word)
    if (!words.length) return prepared.map(one => one[0])
    // What starts with it, the keyboard of that country ("pt:", without a kind behind it), what has it in its name, the rest.
    const begins = [], country = [], names = [], rest = []
    for (const [line, name, more] of prepared) {
        if (words.every(word => here(word, name))) (name.startsWith(" " + words[0]) ? begins : names).push(line)
        else if (words.every(word => here(word, name) || here(word, more))) (line[0].endsWith(":") ? country : rest).push(line)
    }
    // The shortest name is the plain one: "engl us" is English (US), and not English (Mali, US, intl.). Some type "us" or "pt".
    const best = [begins, country, names].find(some => some.length)
    if (!best) return rest
    const plainest = best.concat(names).find(line => line[0] === words.join(" ") + ":") || best.reduce((one, other) => other[1].length < one[1].length ? other : one)
    return [plainest].concat(begins.concat(country, names).filter(line => line !== plainest), rest)
}
