// The sums in the app menu. Run by "Check the scripts": node tests/check-sums.js
const fs = require("fs"), path = require("path");
const file = path.join(__dirname, "../system_files/etc/xdg/quickshell/dms-plugins/myosLook/sums.js");
const answer = new Function(fs.readFileSync(file, "utf8").replace(".pragma library", "") + "\nreturn answer;")();
const wanted = [
    ["12*3,5", ",", "42"], ["12*3.5", ".", "42"], ["12*3.5", ",", "42"], ["(4 + 6) / 2", ".", "5"], ["200 + 10%", ".", "220"], ["200-10%", ".", "180"],
    ["15% * 80", ".", "12"], ["0.1+0.2", ".", "0.3"], ["0,1+0,2", ",", "0,3"], ["1.000,50 + 1", ",", "1001,5"], ["1,000.50 + 1", ".", "1001.5"],
    ["1,000 + 1", ".", "1001"], ["1.000 + 1", ",", "1001"], ["1.000 + 1", ".", "2"], ["2^10", ".", "1024"], ["2^3^2", ".", "512"], ["-3 + 5", ".", "2"],
    ["-2^2", ".", "-4"], ["7 x 8", ".", "56"], ["7x8=", ".", "56"], ["100 ÷ 4", ".", "25"], ["2*(3+4", ".", "14"], ["10/4", ",", "2,5"], ["1/3", ".", "0.333333333333"],
    ["3 * -2", ".", "-6"], ["1.234.567 + 1", ",", "1234568"], ["50%", ".", "0.5"], ["1 000 000", ".", ""],
    // Not sums, so the other lines are shown
    ["firefox", ".", ""], ["7zip", ".", ""], ["2048", ".", ""], ["gta 5", ".", ""], ["c++", ".", ""], ["notepad++", ".", ""], ["1/0", ".", ""],
    ["half-life 2", ".", ""], ["2+", ".", ""], ["2 + + ", ".", ""], ["counter-strike 2", ".", ""], ["1.2.3,4.5 + 1", ".", ""], ["x-plane 12", ".", ""],
    ["alert(1)+1", ".", ""], ["process.exit()", ".", ""], ["(((", ".", ""], ["f1 24", ".", ""],
];
const wrong = wanted.filter(([text, point, right]) => answer(text, point) !== right);
for (const [text, point, right] of wrong)
    console.log(`${text} (${point}) gives "${answer(text, point)}", not "${right}"`);
console.log(wrong.length ? `${wrong.length} wrong` : `${wanted.length} sums are right.`);
process.exit(wrong.length ? 1 : 0);
