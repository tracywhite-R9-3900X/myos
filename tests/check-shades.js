// Can everything in our windows be read, in the dark and in the light look? Counts the contrast like WCAG does:
// 4.5 for text, 3 for frames and signs. Also: does every colour used in a page have a light partner?
const fs = require("fs"), path = require("path")
const dir = path.join(__dirname, "../system_files/usr/share/myos/welcome")
const source = fs.readFileSync(path.join(dir, "shades.js"), "utf8").replace(/^\.(pragma|import).*$/gm, "")
const { light } = new Function(source + "\nreturn { light }")()
const bright = c => {
    const [r, g, b] = [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16) / 255).map(v => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
}
const contrast = (a, b) => { const [x, y] = [bright(a), bright(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05) }
const page = "#0f0e1c", card = "#1b1930", over = "#25223f", standsOut = "#2a2350", chosen = "#403b66"
const pairs = [
    ...[page, card, over, standsOut, chosen, "#2f2a52", "#93000a", "#5c4300", "#6750d0"].map(b => ["#ffffff", b, 4.5]),
    ...[page, card, over, standsOut, "#2f2a52"].map(b => ["#c9c4dd", b, 4.5]),
    ...[page, card, over, "#302c4f"].map(b => ["#e7e3f5", b, 4.5]),
    ["#dcd7ec", page, 4.5], ["#a7a2bd", card, 4.5], ["#ffb4ab", page, 4.5], ["#ffb4ab", card, 4.5], ["#bba8ff", page, 4.5], ["#ffcf70", page, 4.5],
    ["#21124d", "#bba8ff", 4.5], ["#21124d", "#d2c4ff", 4.5], ["#21124d", "#ffb4ab", 4.5],
    ["#8a85a3", page, 3], ["#8a85a3", card, 3], ["#bba8ff", card, 3], ["#bba8ff", "#3b3852", 3], ["#ffb4ab", "#3b3852", 3]
]
let bad = 0
for (const [front, back, least] of pairs) {
    for (const [look, f, b] of [["dark", front, back], ["light", light[front], light[back]]]) {
        if (!f || !b || contrast(f, b) < least) { console.error(`${look}: ${front} on ${back} is ${f} on ${b}: ${f && b ? contrast(f, b).toFixed(2) : "missing"}, needs ${least}`); bad++ }
    }
}
let used = 0
for (const file of fs.readdirSync(dir).filter(f => f.endsWith(".qml"))) {
    for (const [, colour] of fs.readFileSync(path.join(dir, file), "utf8").matchAll(/Shade\.of\("([^"]+)"\)/g)) {
        used++
        if (!light[colour]) { console.error(`${file}: ${colour} has no light partner`); bad++ }
    }
}
if (bad) process.exit(1)
console.log(`${pairs.length} pairs of colours can be read, dark and light. ${used} colours in the pages have both.`)
