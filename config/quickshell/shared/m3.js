.pragma library

// Material 3 Expressive tonal palette resolver.
//
// Every Quickshell session keeps its own Theme singleton but feeds the same
// saved settings.json colours into this helper. In default mode the returned
// tokens are simple aliases of the existing cyan1de palette so component code
// can use the tonal names without changing the classic appearance. In
// m3_expressive mode a full M3 tonal scheme is derived from the saved accent
// and surface colours, honouring dark/light theme mode.

function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v));
}

function isColorObject(value) {
    return value !== null && typeof value === "object"
        && typeof value.r === "number" && typeof value.g === "number"
        && typeof value.b === "number";
}

function parse(value) {
    if (isColorObject(value)) {
        const scale = value.r > 1.001 || value.g > 1.001 || value.b > 1.001 ? 255 : 1;
        return {
            r: clamp(value.r / scale, 0, 1),
            g: clamp(value.g / scale, 0, 1),
            b: clamp(value.b / scale, 0, 1)
        };
    }
    let text = String(value || "").trim();
    if (text.length === 0)
        return { r: 0, g: 0, b: 0 };
    if (text.charAt(0) === "#") {
        let hex = text.substring(1);
        if (hex.length === 3)
            hex = hex[0] + hex[0] + hex[1] + hex[1] + hex[2] + hex[2];
        if (hex.length === 8)
            hex = hex.substring(2);
        if (hex.length === 6) {
            return {
                r: parseInt(hex.substring(0, 2), 16) / 255,
                g: parseInt(hex.substring(2, 4), 16) / 255,
                b: parseInt(hex.substring(4, 6), 16) / 255
            };
        }
    }
    const match = text.match(/rgba?\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)/);
    if (match) {
        return {
            r: clamp(Number(match[1]) / 255, 0, 1),
            g: clamp(Number(match[2]) / 255, 0, 1),
            b: clamp(Number(match[3]) / 255, 0, 1)
        };
    }
    return { r: 0, g: 0, b: 0 };
}

function toHex(c) {
    const r = Math.round(clamp(c.r, 0, 1) * 255);
    const g = Math.round(clamp(c.g, 0, 1) * 255);
    const b = Math.round(clamp(c.b, 0, 1) * 255);
    const h = function (n) {
        const s = n.toString(16);
        return s.length < 2 ? "0" + s : s;
    };
    return "#" + h(r) + h(g) + h(b);
}

function mix(a, b, amount) {
    const ca = parse(a);
    const cb = parse(b);
    const t = clamp(amount, 0, 1);
    return toHex({
        r: ca.r + (cb.r - ca.r) * t,
        g: ca.g + (cb.g - ca.g) * t,
        b: ca.b + (cb.b - ca.b) * t
    });
}

function lighten(c, amount) {
    return mix(c, "#ffffff", amount);
}

function darken(c, amount) {
    return mix(c, "#000000", amount);
}

function luminance(value) {
    const c = parse(value);
    const lin = function (v) {
        return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

function contrastOn(value) {
    return luminance(value) > 0.52 ? "#101418" : "#ffffff";
}

function rgbToHsl(value) {
    const c = parse(value);
    const max = Math.max(c.r, c.g, c.b);
    const min = Math.min(c.r, c.g, c.b);
    const l = (max + min) / 2;
    if (max === min)
        return { h: 0, s: 0, l: l };
    const d = max - min;
    const s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
    let h = 0;
    if (max === c.r)
        h = (c.g - c.b) / d + (c.g < c.b ? 6 : 0);
    else if (max === c.g)
        h = (c.b - c.r) / d + 2;
    else
        h = (c.r - c.g) / d + 4;
    return { h: h * 60, s: s, l: l };
}

function hueToRgb(p, q, t) {
    let v = t;
    if (v < 0) v += 1;
    if (v > 1) v -= 1;
    if (v < 1 / 6) return p + (q - p) * 6 * v;
    if (v < 1 / 2) return q;
    if (v < 2 / 3) return p + (q - p) * (2 / 3 - v) * 6;
    return p;
}

function hslToHex(hsl) {
    const h = ((hsl.h % 360) + 360) % 360 / 360;
    const s = clamp(hsl.s, 0, 1);
    const l = clamp(hsl.l, 0, 1);
    if (s === 0)
        return toHex({ r: l, g: l, b: l });
    const q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    const p = 2 * l - q;
    return toHex({
        r: hueToRgb(p, q, h + 1 / 3),
        g: hueToRgb(p, q, h),
        b: hueToRgb(p, q, h - 1 / 3)
    });
}

function adjust(value, hueDelta, satDelta, lightDelta) {
    const hsl = rgbToHsl(value);
    hsl.h = hsl.h + hueDelta;
    hsl.s = clamp(hsl.s + satDelta, 0, 1);
    hsl.l = clamp(hsl.l + lightDelta, 0.06, 0.94);
    return hslToHex(hsl);
}

function legacy(t) {
    const surface = t.surface || "#11141b";
    const surfaceAlt = t.surfaceAlt || "#171b24";
    const accent = t.accent || "#7cc7f5";
    const bg = t.bg || "#0a0c11";
    return {
        m3: false,
        surfaceContainerLowest: t.bg || bg,
        surfaceContainerLow: t.surface || surface,
        surfaceContainer: t.surface || surface,
        surfaceContainerHigh: t.surfaceAlt || surfaceAlt,
        surfaceContainerHighest: t.hover || surfaceAlt,
        primary: accent,
        onPrimary: t.onAccent || t.accentInk || "#0b3b5a",
        primaryContainer: t.active || accent,
        onPrimaryContainer: t.accentSoft || "#ffffff",
        secondary: t.accentAlt || accent,
        onSecondary: t.onAccent || "#0b3b5a",
        secondaryContainer: t.active || accent,
        onSecondaryContainer: t.accentSoft || "#ffffff",
        tertiary: t.mauve || accent,
        onTertiary: "#101418",
        tertiaryContainer: t.active || accent,
        onTertiaryContainer: t.accentSoft || "#ffffff",
        error: t.red || "#e78a8a",
        onError: "#3b0909",
        outline: t.dim || "#5f6a80",
        outlineVariant: t.border || "#232a37",
        onSurface: t.text || "#cdd6e6",
        onSurfaceVariant: t.subtext || "#8b96ab"
    };
}

function contrastRatio(a, b) {
    const la = luminance(a);
    const lb = luminance(b);
    const hi = Math.max(la, lb);
    const lo = Math.min(la, lb);
    return (hi + 0.05) / (lo + 0.05);
}

function hslHex(h, s, l) {
    return hslToHex({ h: h, s: clamp(s, 0, 1), l: clamp(l, 0.02, 0.98) });
}

// Pick a readable foreground (dark or light ink) for a background while
// keeping a subtle tint of the accent hue.
function readableOn(background, hue, inkSat, darkL, lightL) {
    const sat = clamp(inkSat, 0, 0.16);
    const dark = hslHex(hue, sat, darkL === undefined ? 0.12 : darkL);
    const light = hslHex(hue, sat, lightL === undefined ? 0.96 : lightL);
    return contrastRatio(background, dark) >= contrastRatio(background, light)
        ? dark : light;
}

// Nudge the lightness of an ink color until it clears the target contrast
// against every surface it may sit on. Keeps the hue/saturation intact.
function ensureInk(hue, sat, preferredLightness, backgrounds, towardLight, minRatio) {
    let l = clamp(preferredLightness, 0.02, 0.98);
    let guard = 0;
    while (guard < 48) {
        const candidate = hslHex(hue, sat, l);
        let ok = true;
        for (let i = 0; i < backgrounds.length; i++) {
            if (contrastRatio(candidate, backgrounds[i]) < minRatio) {
                ok = false;
                break;
            }
        }
        if (ok)
            return candidate;
        const next = clamp(l + (towardLight ? 0.02 : -0.02), 0.02, 0.98);
        if (Math.abs(next - l) < 0.0001)
            return candidate;
        l = next;
        guard++;
    }
    return hslHex(hue, sat, l);
}

function resolve(t) {
    if (!t || t.uiStyle !== "m3_expressive")
        return legacy(t || {});

    const light = t.lightMode === true;
    const seedRaw = t.seedAccent || t.accent || "#7cc7f5";
    const seedHsl = rgbToHsl(seedRaw);

    // Accent is the single colour driver in M3 Expressive. Achromatic seeds
    // (near-black, near-white or gray) produce a clean neutral M3 scheme;
    // chromatic seeds tint every tonal container with the accent hue.
    const hasChroma = seedHsl.s > 0.08;
    const hue = hasChroma ? seedHsl.h : 0;
    const surfaceSat = hasChroma
        ? clamp(seedHsl.s * 0.16, 0.03, 0.14) : 0;
    const accentSat = hasChroma
        ? clamp(seedHsl.s * 0.95, 0.42, 0.94) : 0;
    const inkSat = hasChroma ? clamp(surfaceSat * 0.55, 0.015, 0.075) : 0;

    // Tonal surface ladder. Lightness is keyed to the active light/dark mode
    // instead of any stored surface colour, so extreme accents can never make
    // the scheme unreadable.
    let lowest;
    let low;
    let container;
    let high;
    let highest;
    if (light) {
        lowest = hslHex(hue, surfaceSat * 0.35, 0.985);
        low = hslHex(hue, surfaceSat * 0.55, 0.957);
        container = hslHex(hue, surfaceSat * 0.70, 0.936);
        high = hslHex(hue, surfaceSat * 0.85, 0.905);
        highest = hslHex(hue, surfaceSat, 0.865);
    } else {
        lowest = hslHex(hue, surfaceSat * 0.55, 0.045);
        low = hslHex(hue, surfaceSat * 0.75, 0.065);
        container = hslHex(hue, surfaceSat, 0.090);
        high = hslHex(hue, surfaceSat, 0.128);
        highest = hslHex(hue, clamp(surfaceSat * 1.1, 0, 0.16), 0.175);
    }

    const primary = hslHex(hue, accentSat, light ? 0.36 : 0.74);
    const onPrimary = readableOn(primary, hue, inkSat, 0.10, 0.97);

    const secondaryHue = (hue - 30 + 360) % 360;
    const secondarySat = hasChroma
        ? clamp(seedHsl.s * 0.55, 0.24, 0.58) : 0;
    const secondary = hslHex(secondaryHue, secondarySat, light ? 0.40 : 0.68);
    const onSecondary = readableOn(secondary, secondaryHue, inkSat, 0.10, 0.97);

    const tertiaryHue = (hue + 70) % 360;
    const tertiarySat = hasChroma
        ? clamp(seedHsl.s * 0.85, 0.30, 0.82) : 0;
    const tertiary = hslHex(tertiaryHue, tertiarySat, light ? 0.36 : 0.72);
    const onTertiary = readableOn(tertiary, tertiaryHue, inkSat, 0.10, 0.97);

    const primaryContainer = light
        ? hslHex(hue, accentSat * 0.42, 0.86)
        : hslHex(hue, accentSat * 0.62, 0.28);
    const onPrimaryContainer = readableOn(primaryContainer, hue, inkSat);

    const secondaryContainer = light
        ? hslHex(secondaryHue, secondarySat * 0.45, 0.85)
        : hslHex(secondaryHue, secondarySat * 0.58, 0.275);
    const onSecondaryContainer = readableOn(secondaryContainer, secondaryHue, inkSat);

    const tertiaryContainer = light
        ? hslHex(tertiaryHue, tertiarySat * 0.45, 0.85)
        : hslHex(tertiaryHue, tertiarySat * 0.58, 0.28);
    const onTertiaryContainer = readableOn(tertiaryContainer, tertiaryHue, inkSat);

    // Text/font ink always gets a contrast guard against every surface role in
    // the active mode, even if the accent is pure black, pure white or highly
    // saturated.
    const surfaceBackgrounds = [lowest, low, container, high, highest];
    const onSurface = ensureInk(hue, inkSat, light ? 0.12 : 0.93,
        surfaceBackgrounds, !light, 7.0);
    const onSurfaceVariant = ensureInk(hue, clamp(inkSat * 1.1, 0, 0.10),
        light ? 0.34 : 0.76, [container, high, highest, lowest], !light, 4.5);

    const outline = ensureInk(hue, clamp(surfaceSat * 0.9, 0, 0.12),
        light ? 0.50 : 0.52, [container, high, highest, lowest], !light, 2.6);
    const outlineVariant = light
        ? hslHex(hue, clamp(surfaceSat * 0.8, 0, 0.12), 0.78)
        : hslHex(hue, clamp(surfaceSat * 0.9, 0, 0.14), 0.28);

    const error = light ? "#b3261e" : "#ffb4ab";
    const onError = light ? "#ffffff" : "#690005";

    return {
        m3: true,
        surfaceContainerLowest: lowest,
        surfaceContainerLow: low,
        surfaceContainer: container,
        surfaceContainerHigh: high,
        surfaceContainerHighest: highest,
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: primaryContainer,
        onPrimaryContainer: onPrimaryContainer,
        secondary: secondary,
        onSecondary: onSecondary,
        secondaryContainer: secondaryContainer,
        onSecondaryContainer: onSecondaryContainer,
        tertiary: tertiary,
        onTertiary: onTertiary,
        tertiaryContainer: tertiaryContainer,
        onTertiaryContainer: onTertiaryContainer,
        error: error,
        onError: onError,
        outline: outline,
        outlineVariant: outlineVariant,
        onSurface: onSurface,
        onSurfaceVariant: onSurfaceVariant
    };
}
