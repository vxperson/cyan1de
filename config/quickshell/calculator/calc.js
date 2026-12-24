.pragma library

// Safe recursive-descent calculator evaluator for cyan1de Calculator.

function tokenize(src) {
    const tokens = [];
    let i = 0;
    const s = String(src || "");
    const ops = { "+": "+", "-": "-", "\u2212": "-", "*": "*", "\u00d7": "*", "\u00b7": "*",
                  "/": "/", "\u00f7": "/", "^": "^" };
    while (i < s.length) {
        const c = s[i];
        if (c === " " || c === "\t" || c === "\n" || c === "\r") {
            i++;
            continue;
        }
        if (c >= "0" && c <= "9" || c === ".") {
            const m = /^(?:\d+\.?\d*|\.\d+)/.exec(s.slice(i));
            if (!m)
                return null;
            tokens.push({ type: "num", value: parseFloat(m[0]) });
            i += m[0].length;
            continue;
        }
        if (ops[c]) {
            tokens.push({ type: "op", value: ops[c] });
            i++;
            continue;
        }
        if (c === "(") { tokens.push({ type: "lparen" }); i++; continue; }
        if (c === ")") { tokens.push({ type: "rparen" }); i++; continue; }
        if (c === "^") { tokens.push({ type: "op", value: "^" }); i++; continue; }
        if (c === "%") { tokens.push({ type: "postfix", value: "%" }); i++; continue; }
        if (c === "!") { tokens.push({ type: "postfix", value: "!" }); i++; continue; }
        if (c === "\u03c0" || c === "π") { tokens.push({ type: "const", value: Math.PI }); i++; continue; }
        if (c === "\u221a" || c === "√") { tokens.push({ type: "func", value: "sqrt" }); i++; continue; }
        if (/[a-zA-Z]/.test(c)) {
            const m = /^[a-zA-Z]+/.exec(s.slice(i));
            const w = m[0].toLowerCase();
            if (w === "pi") tokens.push({ type: "const", value: Math.PI });
            else if (w === "e") tokens.push({ type: "const", value: Math.E });
            else if (["sin", "cos", "tan", "asin", "acos", "atan", "ln", "log", "sqrt", "abs"].indexOf(w) >= 0)
                tokens.push({ type: "func", value: w });
            else
                return null;
            i += m[0].length;
            continue;
        }
        return null;
    }
    return tokens;
}

function factorial(v) {
    if (v < 0 || Math.abs(v - Math.round(v)) > 1e-9 || v > 170)
        throw new Error("Invalid factorial");
    const n = Math.round(v);
    let r = 1;
    for (let i = 2; i <= n; i++)
        r *= i;
    return r;
}

function evaluate(expression, angleMode) {
    const tokens = tokenize(expression);
    if (!tokens)
        return { ok: false, error: "Invalid expression" };
    if (tokens.length === 0)
        return { ok: false, error: "Empty" };
    let pos = 0;
    const deg = String(angleMode || "DEG").toUpperCase() === "DEG";
    const peek = () => pos < tokens.length ? tokens[pos] : null;
    const take = () => tokens[pos++];
    const expectRParen = () => {
        const t = take();
        if (!t || t.type !== "rparen")
            throw new Error("Missing parenthesis");
    };
    const toRad = x => deg ? x * Math.PI / 180 : x;
    const fromRad = x => deg ? x * 180 / Math.PI : x;
    function applyFunc(name, v) {
        switch (name) {
        case "sin": return Math.sin(toRad(v));
        case "cos": return Math.cos(toRad(v));
        case "tan": return Math.tan(toRad(v));
        case "asin": return fromRad(Math.asin(v));
        case "acos": return fromRad(Math.acos(v));
        case "atan": return fromRad(Math.atan(v));
        case "ln": return Math.log(v);
        case "log": return Math.log(v) / Math.LN10;
        case "sqrt": return Math.sqrt(v);
        case "abs": return Math.abs(v);
        }
        throw new Error("Unknown function");
    }
    function parsePrimary() {
        const t = take();
        if (!t)
            throw new Error("Incomplete expression");
        if (t.type === "num")
            return t.value;
        if (t.type === "const")
            return t.value;
        if (t.type === "lparen") {
            const v = parseExpr();
            expectRParen();
            return v;
        }
        if (t.type === "func") {
            const nx = peek();
            let arg;
            if (nx && nx.type === "lparen") {
                take();
                arg = parseExpr();
                expectRParen();
            } else {
                arg = parseUnary();
            }
            return applyFunc(t.value, arg);
        }
        throw new Error("Unexpected token");
    }
    function parsePostfix() {
        let v = parsePrimary();
        while (peek() && peek().type === "postfix") {
            const op = take().value;
            if (op === "%") v = v / 100;
            else if (op === "!") v = factorial(v);
        }
        return v;
    }
    function parsePower() {
        let base = parsePostfix();
        if (peek() && peek().type === "op" && peek().value === "^") {
            take();
            const exp = parseUnary();
            base = Math.pow(base, exp);
        }
        return base;
    }
    function parseUnary() {
        const t = peek();
        if (t && t.type === "op" && (t.value === "+" || t.value === "-")) {
            take();
            const v = parseUnary();
            return t.value === "-" ? -v : v;
        }
        return parsePower();
    }
    function startsPrimary(t) {
        return !!t && (t.type === "num" || t.type === "const" || t.type === "func" || t.type === "lparen");
    }
    function parseTerm() {
        let v = parseUnary();
        while (true) {
            const t = peek();
            if (!t)
                break;
            if (t.type === "op" && (t.value === "*" || t.value === "/")) {
                take();
                const rhs = parseUnary();
                if (t.value === "/" && rhs === 0)
                    throw new Error("Division by zero");
                v = t.value === "*" ? v * rhs : v / rhs;
            } else if (startsPrimary(t)) {
                const rhs = parseUnary();
                v = v * rhs;
            } else {
                break;
            }
        }
        return v;
    }
    function parseExpr() {
        let v = parseTerm();
        while (peek() && peek().type === "op" && (peek().value === "+" || peek().value === "-")) {
            const op = take().value;
            const rhs = parseTerm();
            v = op === "+" ? v + rhs : v - rhs;
        }
        return v;
    }
    try {
        const value = parseExpr();
        if (pos !== tokens.length)
            throw new Error("Invalid expression");
        if (typeof value !== "number" || !isFinite(value))
            throw new Error("Undefined");
        return { ok: true, value: value };
    } catch (e) {
        return { ok: false, error: (e && e.message) ? e.message : "Error" };
    }
}

function format(v) {
    if (typeof v !== "number" || !isFinite(v))
        return "Error";
    if (Math.abs(v) < 1e-12)
        v = 0;
    if (Math.abs(v) >= 1e12 || (Math.abs(v) > 0 && Math.abs(v) < 1e-9)) {
        let s = v.toExponential(8);
        s = s.replace(/(\.\d*?)0+e/, "$1e").replace(/\.e/, "e");
        return s;
    }
    const r = Number(v.toPrecision(12));
    let s = String(r);
    if (s.indexOf("e") >= 0 || s.indexOf("E") >= 0) {
        let e = Number(v.toPrecision(10)).toExponential(8);
        e = e.replace(/(\.\d*?)0+e/, "$1e").replace(/\.e/, "e");
        return e;
    }
    return s;
}
