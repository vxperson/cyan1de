#version 440
// Procedural Spotify beat edge ribbon for cyan1de (M3 Expressive).
// Compiled with: /usr/lib/qt6/bin/qsb --qt6 -o beat_spikes.frag.qsb beat_spikes.frag
//
// Each narrow strip renders a sleek, continuous vertical "wavy road": the
// outer edge pins to the screen edge at depth 0, while a small smooth
// multi-harmonic inner contour glides slowly and surges inward with the
// existing beat envelope. Wave phase travels at a steady, calm rate supplied
// by the QML side (independent of beat spikes); beat/kick only drive depth,
// glow, and fill intensity. Theme polarity comes from darkMode + palette
// colors. All alpha fades to zero before the inner strip edge and around the
// bar, so no rectangular window seam is ever visible.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float phase;
    float beat;
    float kick;
    float low;
    float mid;
    float high;
    float mirror;
    float darkMode;
    float barTop;
    float barBottom;
    vec4 primaryColor;
    vec4 secondaryColor;
};

// Smooth multi-harmonic contour. All temporal terms use the steady slow phase
// (no beat-multiplied time), so motion stays calm and beat only changes depth.
float roadContour(float y, float p, float beat, float kick, float low,
        float mid, float high, float sideSeed) {
    const float TAU = 6.28318530718;
    float drive = clamp(beat * 1.12 + kick * 0.48, 0.0, 1.35);
    float yp = y + sideSeed * 0.071;
    float wavePhase = p + sideSeed;
    float slowWarp = 0.55 * sin(p * 0.62 + yp * 6.0 + sideSeed)
        + 0.32 * sin(p * 0.93 - yp * 9.0 + 1.7);

    float w1 = sin(yp * TAU * 3.0 + wavePhase * 1.15 + slowWarp);
    float w2 = 0.58 * sin(yp * TAU * 5.0 - wavePhase * 1.75 + 1.35
        + 0.45 * sin(p * 0.48 + yp * 5.0 + sideSeed * 1.7));
    float w3 = 0.32 * sin(yp * TAU * 8.0 + wavePhase * 2.45 + 2.1
        + 0.35 * sin(p * 0.74 - yp * 12.0));
    float w4 = 0.17 * sin(yp * TAU * 13.0 - wavePhase * 3.1 + 0.65
        + sideSeed * 0.8);
    float w5 = 0.09 * sin(yp * TAU * 19.0 + wavePhase * 3.8 + 2.9);
    float organic = (w1 + w2 + w3 + w4 + w5) / 2.16;

    // Balanced resting width (~13-18 px) with slow breathing and moderate
    // beat excursions peaking around 35-55 px, still well inside the strip.
    float breathing = 0.018 * sin(yp * TAU * 2.0 + p * 0.40 + sideSeed)
        + 0.012 * sin(yp * TAU * 4.0 - p * 0.31 + 1.6 + sideSeed * 1.3);
    float base = itemSize.x * (0.135 + breathing);
    float swing = itemSize.x * (0.080 + 0.075 * beat + 0.050 * kick
        + 0.032 * low + 0.014 * mid + 0.008 * high);
    float surge = itemSize.x * (0.11 * beat + 0.085 * kick + 0.02 * drive);
    float contour = base + swing * organic + surge;
    return clamp(contour, 5.0, min(54.0, itemSize.x * 0.46));
}

void main() {
    vec2 uv = qt_TexCoord0;
    float u = mix(uv.x, 1.0 - uv.x, step(0.5, mirror));
    float depth = u * itemSize.x;
    float y = uv.y;
    float p = phase;
    const float TAU = 6.28318530718;

    float dark = step(0.5, darkMode);
    float sideSeed = step(0.5, mirror) * 2.37;
    float drive = clamp(beat * 1.1 + kick * 0.45, 0.0, 1.25);
    float spectrum = clamp(low * 0.42 + mid * 0.34 + high * 0.24, 0.0, 1.0);
    float contour = roadContour(y, p, beat, kick, low, mid, high, sideSeed);
    float d = contour - depth;                 // > 0 inside the ribbon
    float inside = smoothstep(-1.1, 1.1, d);
    float depthT = clamp(depth / max(contour, 1.0), 0.0, 1.0);

    // Slow elevation/shimmer glides; beat only scales their brightness/alpha.
    float elev = 0.5 + 0.5 * sin(y * TAU * 4.0 - p * 0.61
        + 1.35 * sin(p * 0.29 + y * 8.0));
    float shimmer = 0.5 + 0.5 * sin(y * TAU * 7.0 + p * 0.83
        - 0.9 * sin(p * 0.38));

    vec3 cA = primaryColor.rgb;
    vec3 cB = secondaryColor.rgb;

    // --- Soft outer glow halo -------------------------------------------
    float outside = max(0.0, depth - contour);
    float glowWidth = 4.0 + 6.5 * beat + 5.0 * kick + 2.5 * low;
    float glow = exp(-outside / max(1.0, glowWidth))
        * (0.15 + 0.27 * beat + 0.16 * kick + 0.09 * low);
    vec3 glowCol = mix(cB, cA, 0.45);
    float aGlow = clamp(glow, 0.0, 0.60) * mix(1.0, 0.52, dark);
    vec3 premul = glowCol * aGlow;
    float accA = aGlow;

    // --- Main ribbon fill ------------------------------------------------
    vec3 fillCol = mix(cA, cB, smoothstep(0.10, 0.96, depthT) * 0.72);
    fillCol = mix(fillCol, cA, 0.28 * elev);
    fillCol += cA * (0.10 + 0.25 * elev + 0.22 * shimmer * (0.35 + 0.65 * beat))
        * (1.0 - depthT * 0.55);
    fillCol += cB * 0.10 * spectrum * depthT;
    float fillA = inside
        * (0.28 + 0.18 * drive + 0.12 * spectrum + 0.10 * elev + 0.06 * shimmer)
        * (0.72 + 0.28 * depthT);
    fillA *= mix(1.0, 0.56, dark);
    fillA = clamp(fillA, 0.0, mix(0.84, 0.60, dark));
    premul = fillCol * fillA + premul * (1.0 - fillA);
    accA = fillA + accA * (1.0 - fillA);

    // --- Inner elevation lane (thin secondary contour) -------------------
    float laneDepth = contour * (0.54 + 0.06 * sin(y * TAU * 2.0 + p * 0.44
        + sideSeed));
    float lane = 1.0 - smoothstep(0.45, 1.85, abs(depth - laneDepth));
    float aLane = clamp(lane * (0.16 + 0.12 * beat + 0.06 * elev), 0.0, 0.48)
        * mix(1.0, 0.50, dark);
    vec3 laneCol = mix(cA, cB, 0.38);
    premul = laneCol * aLane + premul * (1.0 - aLane);
    accA = aLane + accA * (1.0 - aLane);

    // --- Undulating contour edge + halo ridge ----------------------------
    float strokeW = 1.20 + 0.90 * beat + 0.60 * kick;
    float edgeLine = 1.0 - smoothstep(strokeW - 0.70, strokeW + 1.05, abs(d));
    float edgeHalo = exp(-abs(d) / (2.8 + 5.5 * beat + 4.0 * kick))
        * (0.22 + 0.34 * beat + 0.18 * kick);
    float aEdge = clamp(edgeLine * (0.72 + 0.28 * beat)
        + edgeHalo * (0.55 + 0.35 * beat), 0.0, 1.0)
        * mix(1.0, 0.46, dark);
    vec3 edgeCol = mix(cB, cA, 0.35 + 0.2 * shimmer);
    // Only light mode lifts the ridge toward off-white; dark mode stays deep
    // charcoal/tinted with a subtle tonal edge.
    edgeCol = mix(edgeCol, vec3(1.0),
        (0.20 + 0.20 * beat) * (1.0 - dark));
    premul = edgeCol * aEdge + premul * (1.0 - aEdge);
    accA = aEdge + accA * (1.0 - aEdge);

    // --- Subtle tonal rim at the screen edge -----------------------------
    float rim = exp(-depth / (3.2 + 3.5 * beat)) * (0.10 + 0.16 * beat);
    float aRim = clamp(rim, 0.0, 0.32) * mix(1.0, 0.55, dark);
    premul = cA * aRim + premul * (1.0 - aRim);
    accA = aRim + accA * (1.0 - aRim);

    // --- Clean transparent margins --------------------------------------
    // Fade completely before the inner strip edge, plus stay clear of the
    // top/bottom bar zones so the overlay never reveals a rectangular border
    // or washes over bar icons.
    float innerFade = 1.0 - smoothstep(itemSize.x * 0.82,
        itemSize.x - 4.0, depth);
    float topFade = barTop > 0.0
        ? smoothstep(barTop, barTop + 0.035, y) : 1.0;
    float bottomFade = barBottom > 0.0
        ? smoothstep(barBottom, barBottom + 0.035, 1.0 - y) : 1.0;
    float mask = clamp(innerFade * topFade * bottomFade, 0.0, 1.0);

    accA = clamp(accA * mask, 0.0, 1.0);
    premul = clamp(premul * mask, 0.0, 1.0);
    fragColor = vec4(premul, accA) * qt_Opacity;
}
