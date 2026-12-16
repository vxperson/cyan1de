.pragma library

// Shared geometry for the unified wrap frame. `gap` stays fixed at 7px while
// the top-bar strip uses the current panel height. Kept in one place so the
// lightweight edge strips and the full-screen glass mask cannot diverge.
function framePath(ctx, w, h, t, edge, radius) {
    const gap = 7;
    if (gap <= 0 || t <= 0)
        return false;

    ctx.beginPath();

    if (edge === "top") {
        ctx.moveTo(0, t);
        ctx.lineTo(0, h);
        ctx.lineTo(w, h);
        ctx.lineTo(w, t);
        ctx.lineTo(w - gap - radius, t);
        ctx.arc(w - gap - radius, t + radius, radius,
            -Math.PI / 2, 0, false);
        ctx.lineTo(w - gap, h - gap - radius);
        ctx.arc(w - gap - radius, h - gap - radius, radius,
            0, Math.PI / 2, false);
        ctx.lineTo(gap + radius, h - gap);
        ctx.arc(gap + radius, h - gap - radius, radius,
            Math.PI / 2, Math.PI, false);
        ctx.lineTo(gap, t + radius);
        ctx.arc(gap + radius, t + radius, radius,
            Math.PI, Math.PI * 1.5, false);
    } else if (edge === "bottom") {
        ctx.moveTo(0, h - t);
        ctx.lineTo(0, 0);
        ctx.lineTo(w, 0);
        ctx.lineTo(w, h - t);
        ctx.lineTo(w - gap - radius, h - t);
        ctx.arc(w - gap - radius, h - t - radius, radius,
            Math.PI / 2, 0, true);
        ctx.lineTo(w - gap, gap + radius);
        ctx.arc(w - gap - radius, gap + radius, radius,
            0, -Math.PI / 2, true);
        ctx.lineTo(gap + radius, gap);
        ctx.arc(gap + radius, gap + radius, radius,
            -Math.PI / 2, -Math.PI, true);
        ctx.lineTo(gap, h - t - radius);
        ctx.arc(gap + radius, h - t - radius, radius,
            Math.PI, Math.PI / 2, true);
    } else if (edge === "left") {
        ctx.moveTo(t, 0);
        ctx.lineTo(w, 0);
        ctx.lineTo(w, h);
        ctx.lineTo(t, h);
        ctx.lineTo(t, h - gap - radius);
        ctx.arc(t + radius, h - gap - radius, radius,
            Math.PI, Math.PI / 2, true);
        ctx.lineTo(w - gap - radius, h - gap);
        ctx.arc(w - gap - radius, h - gap - radius, radius,
            Math.PI / 2, 0, true);
        ctx.lineTo(w - gap, gap + radius);
        ctx.arc(w - gap - radius, gap + radius, radius,
            0, -Math.PI / 2, true);
        ctx.lineTo(t + radius, gap);
        ctx.arc(t + radius, gap + radius, radius,
            -Math.PI / 2, Math.PI, true);
    } else {
        ctx.moveTo(w - t, 0);
        ctx.lineTo(0, 0);
        ctx.lineTo(0, h);
        ctx.lineTo(w - t, h);
        ctx.lineTo(w - t, h - gap - radius);
        ctx.arc(w - t - radius, h - gap - radius, radius,
            0, Math.PI / 2, false);
        ctx.lineTo(gap + radius, h - gap);
        ctx.arc(gap + radius, h - gap - radius, radius,
            Math.PI / 2, Math.PI, false);
        ctx.lineTo(gap, gap + radius);
        ctx.arc(gap + radius, gap + radius, radius,
            Math.PI, Math.PI * 1.5, false);
        ctx.lineTo(w - t - radius, gap);
        ctx.arc(w - t - radius, gap + radius, radius,
            -Math.PI / 2, 0, false);
    }

    ctx.closePath();
    return true;
}
