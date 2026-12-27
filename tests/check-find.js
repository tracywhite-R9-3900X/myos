// The search for a keyboard or a city: what someone types, and what must be on top then.
const fs = require("fs")
const source = fs.readFileSync("system_files/usr/share/myos/welcome/find.js", "utf8").replace(".pragma library", "")
const find = new Function(source + "; return {prepare, search}")()
const lines = [
    ["epo:pt", "Esperanto (Portugal, Nativo)", "", "", "Esperanto (Portugal, Nativo) epo PT Portugal"], ["pt:mac", "Portuguese (Macintosh)", "", "", "Português (Macintosh) pt PT Portugal"],
    ["pt:", "Portuguese", "", "", "Português pt PT Portugal"], ["br:", "Portuguese (Brazil)", "", "", "Português (Brasil) br BR Brazil Brasil"],
    ["ml:us-intl", "English (Mali, US, intl.)", "", "", "Inglês (Mali, US, intl.) ml ML"], ["us:", "English (US)", "", "", "Inglês (US) us US United States"], ["vn:us", "Vietnamese (US)", "", "", "vn VN Vietnam"],
    ["America/Sao_Paulo", "São Paulo", "Brazil", "12:00", "São Paulo Brasil"], ["Europe/Lisbon", "Lisbon", "Portugal", "15:00", "Lisboa Portugal"]]
const ready = find.prepare(lines)
let wrong = 0
for (const [typed, first] of [["portug", "pt:"], ["portuguese", "pt:"], ["pt", "pt:"], ["us", "us:"], ["engl us", "us:"], ["ingles", "us:"], ["brazil", "br:"], ["sao paulo", "America/Sao_Paulo"], ["SÃO", "America/Sao_Paulo"], ["lisboa", "Europe/Lisbon"], ["", "epo:pt"], ["zzz", undefined]]) {
    const got = find.search(ready, typed)[0]?.[0]
    if (got !== first) { wrong++; console.log(`"${typed}" finds ${got} first, and not ${first}`) }
}
console.log(wrong ? `${wrong} wrong` : "The search finds the right ones.")
process.exit(wrong ? 1 : 0)
