.pragma library
// Works out what someone typed, like 12 * 3,5 or (4 + 6) / 2 or 200 + 10%. It only knows numbers, so nothing typed can
// ever run as a program. Checked by tests/check-sums.js.

// "1.000,50" and "1,000.50" both mean a thousand and a half. When there is only one sign it depends on the language.
function number(text, point) {
    const other = point === "," ? "." : ",";
    const points = text.split(point).length - 1, others = text.split(other).length - 1;
    let decimal = "";
    if (points && others)
        decimal = text.lastIndexOf(point) > text.lastIndexOf(other) ? point : other;
    else if (points === 1)
        decimal = point;
    else if (others === 1 && !/^\d{1,3}[.,]\d{3}$/.test(text))
        decimal = other;
    const at = decimal ? text.lastIndexOf(decimal) : text.length;
    const whole = text.slice(0, at), rest = text.slice(at + 1);
    if (!/^(\d*|\d{1,3}(\.\d{3})+|\d{1,3}(,\d{3})+)$/.test(whole) || /[.,]/.test(rest))
        return NaN;
    return parseFloat((whole.replace(/[.,]/g, "") || "0") + "." + (rest || "0"));
}

// The answer as text, or nothing when it is not a sum
function answer(text, point) {
    const parts = text.replace(/=\s*$/, "").replace(/(\d)\s*[xX]\s*(?=[\d(.,-])/g, "$1*").match(/[\d.,]*\d[.,]?|[-+*/^()%×÷−:]|\S/g) || [];
    if (!parts.some(p => /\d/.test(p)) || !parts.some(p => /^[-+*/^%×÷−:]$/.test(p)))
        return "";
    let at = 0, wrong = false;
    const next = signs => at < parts.length && signs.includes(parts[at]) ? parts[at++] : "";
    // Each gives [value, was it a percentage?]
    function one() {
        if (next(["-", "−"]))
            return [-power()[0], false];
        if (next(["+"]))
            return power();
        if (next(["("])) {
            const inside = sum();
            if (!next([")"]) && at < parts.length)
                wrong = true;
            return [inside, false];
        }
        if (at < parts.length && /\d/.test(parts[at]))
            return [number(parts[at++], point), false];
        wrong = true;
        return [NaN, false];
    }
    function power() {
        const base = one();
        if (next(["^"]))
            return [Math.pow(base[0], power()[0]), false];
        return next(["%"]) ? [base[0] / 100, true] : base;
    }
    function product() {
        let left = power(), sign;
        while ((sign = next(["*", "×", "/", "÷", ":"]))) {
            const right = power()[0];
            left = [sign === "*" || sign === "×" ? left[0] * right : left[0] / right, false];
        }
        return left;
    }
    function sum() {
        let left = product()[0], sign;
        while ((sign = next(["+", "-", "−"]))) {
            const right = product();
            const amount = right[1] ? left * right[0] : right[0]; // 200 + 10% is 220
            left = sign === "+" ? left + amount : left - amount;
        }
        return left;
    }
    const value = sum();
    if (wrong || at < parts.length || !isFinite(value))
        return "";
    // 0.1 + 0.2 is 0.3 and nothing longer
    return String(parseFloat(value.toPrecision(12))).replace(".", point);
}
