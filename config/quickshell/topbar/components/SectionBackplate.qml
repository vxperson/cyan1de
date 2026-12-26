import QtQuick

// Unified-layout section backplate.
//
// The backplate's live target is the section Flow's current geometry. A QML
// Behavior on a continuously changing width/x target resets its animation on
// every frame (stalling behind hover-expanded action pills), so this component
// integrates the damped spring itself with continuous velocity. Geometry stays
// tightly coupled during hover changes and still gets a spring settle/bounce
// on discrete section size changes. Only x/y/width/height change; colours come
// straight from Theme.unifiedSectionPillFill exactly as before.
Rectangle {
    id: root

    property Item section: null
    property bool verticalBar: false
    property real outerX: 0
    property real outerY: 0
    property real outerWidth: 0
    property real outerHeight: 0
    property real pad: 7
    property real thickness: 26
    property real fade: 1
    property bool active: false

    // Mode-aware geometry spring:
    //   M3 Expressive: lively Pixel spring (spring 4.2, damping 0.60).
    //   Default: stiff critical spring, fast and wobble-free.
    readonly property real spring: Theme.m3Expressive ? 4.2 : 32.0
    readonly property real damping: Theme.m3Expressive ? 0.60 : 1.0
    // Frame-integrated spring constants (damping is the damping ratio).
    // The stiffness scale keeps the M3E response crisp at 280Hz while still
    // producing a visible Pixel settle; Default is stiff and critically damped.
    readonly property real stiffness: root.spring * 400.0
    readonly property real dampingCoeff: 2.0 * root.damping
        * Math.sqrt(root.stiffness)
    // Small velocity lead keeps the spring tightly coupled to a moving
    // section (hover expansion) while discrete jumps still get full bounce.
    readonly property real leadFactor: 0.8

    readonly property real targetWidth: root.verticalBar
        ? Math.min(root.thickness, root.outerWidth)
        : (root.section ? root.section.implicitWidth + root.pad * 2 : 0)
    readonly property real targetHeight: root.verticalBar
        ? (root.section ? root.section.implicitHeight + root.pad * 2 : 0)
        : Math.min(root.thickness, root.outerHeight)
    readonly property real targetX: root.verticalBar
        ? root.outerX + (root.outerWidth - root.targetWidth) / 2
        : (root.section ? root.section.x - root.pad : 0)
    readonly property real targetY: root.verticalBar
        ? (root.section ? root.section.y - root.pad : 0)
        : root.outerY + (root.outerHeight - root.targetHeight) / 2

    // Spring state.
    property real visualX: 0
    property real visualY: 0
    property real visualWidth: 0
    property real visualHeight: 0
    property real velX: 0
    property real velY: 0
    property real velWidth: 0
    property real velHeight: 0
    property real prevTargetX: 0
    property real prevTargetY: 0
    property real prevTargetWidth: 0
    property real prevTargetHeight: 0
    property real targetVelX: 0
    property real targetVelY: 0
    property real targetVelWidth: 0
    property real targetVelHeight: 0
    property real targetAgeX: 0
    property real targetAgeY: 0
    property real targetAgeWidth: 0
    property real targetAgeHeight: 0
    property bool ready: false
    property bool tracking: false

    x: visualX
    y: visualY
    width: visualWidth
    height: visualHeight
    radius: Theme.m3BarRadius
    color: Theme.unifiedSectionPillFill
    border.width: 0
    z: -1
    visible: active
    opacity: fade

    Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
    Behavior on radius {
        enabled: !Theme.motionOff && active
        SpringAnimation {
            spring: root.spring
            damping: root.damping
            mass: Theme.m3eMass
            epsilon: Theme.m3ePixelEpsilon
        }
    }

    function snap() {
        visualX = targetX;
        visualY = targetY;
        visualWidth = targetWidth;
        visualHeight = targetHeight;
        velX = 0;
        velY = 0;
        velWidth = 0;
        velHeight = 0;
        prevTargetX = targetX;
        prevTargetY = targetY;
        prevTargetWidth = targetWidth;
        prevTargetHeight = targetHeight;
        targetVelX = 0;
        targetVelY = 0;
        targetVelWidth = 0;
        targetVelHeight = 0;
        targetAgeX = 0;
        targetAgeY = 0;
        targetAgeWidth = 0;
        targetAgeHeight = 0;
        tracking = false;
    }

    function updateTargetVelocity(target, prev, vel, age, dt) {
        // Section SpringAnimations can update at 60Hz while this integrator
        // renders at 280Hz. Measure velocity over the interval since the last
        // target change, not per empty frame, so feed-forward stays accurate.
        if (Math.abs(target - prev) > 0.0001) {
            const elapsed = Math.max(dt, age + dt);
            const raw = (target - prev) / elapsed;
            // Genuine layout jumps are clean steps (no feed-forward) so the
            // spring itself supplies the bounce.
            const nextVel = (Math.abs(raw) < 1500
                && Math.abs(target - prev) < 24) ? raw : 0;
            return [nextVel, 0, target];
        }
        const nextAge = age + dt;
        return [nextAge > 0.035 ? 0 : vel, nextAge, prev];
    }

    function predictedTarget(target, vel) {
        return target + root.leadFactor
            * (root.dampingCoeff / root.stiffness) * vel;
    }

    function step(frameDelta) {
        if (!root.active || !root.section) {
            root.snap();
            return;
        }
        const raw = Number(frameDelta);
        const frameDt = Number.isFinite(raw) && raw > 0
            ? Math.min(0.05, Math.max(0.0005, raw)) : 1 / 60;

        // Update target-velocity estimates once per rendered frame.
        let r = root.updateTargetVelocity(root.targetX, root.prevTargetX,
            root.targetVelX, root.targetAgeX, frameDt);
        root.targetVelX = r[0]; root.targetAgeX = r[1]; root.prevTargetX = r[2];
        r = root.updateTargetVelocity(root.targetY, root.prevTargetY,
            root.targetVelY, root.targetAgeY, frameDt);
        root.targetVelY = r[0]; root.targetAgeY = r[1]; root.prevTargetY = r[2];
        r = root.updateTargetVelocity(root.targetWidth, root.prevTargetWidth,
            root.targetVelWidth, root.targetAgeWidth, frameDt);
        root.targetVelWidth = r[0]; root.targetAgeWidth = r[1]; root.prevTargetWidth = r[2];
        r = root.updateTargetVelocity(root.targetHeight, root.prevTargetHeight,
            root.targetVelHeight, root.targetAgeHeight, frameDt);
        root.targetVelHeight = r[0]; root.targetAgeHeight = r[1]; root.prevTargetHeight = r[2];

        const px = root.predictedTarget(root.targetX, root.targetVelX);
        const py = root.predictedTarget(root.targetY, root.targetVelY);
        const pw = root.predictedTarget(root.targetWidth, root.targetVelWidth);
        const ph = root.predictedTarget(root.targetHeight, root.targetVelHeight);

        // Sub-step long frames so the stiff Default spring stays stable on
        // slower outputs while the M3E spring stays smooth at 280Hz.
        const steps = Math.max(1, Math.min(6, Math.ceil(frameDt / 0.005)));
        const dt = frameDt / steps;
        for (let i = 0; i < steps; i++) {
            const ax = root.stiffness * (px - root.visualX)
                - root.dampingCoeff * root.velX;
            root.velX += ax * dt;
            root.visualX += root.velX * dt;

            const ay = root.stiffness * (py - root.visualY)
                - root.dampingCoeff * root.velY;
            root.velY += ay * dt;
            root.visualY += root.velY * dt;

            const aw = root.stiffness * (pw - root.visualWidth)
                - root.dampingCoeff * root.velWidth;
            root.velWidth += aw * dt;
            root.visualWidth += root.velWidth * dt;

            const ah = root.stiffness * (ph - root.visualHeight)
                - root.dampingCoeff * root.velHeight;
            root.velHeight += ah * dt;
            root.visualHeight += root.velHeight * dt;
        }

        if (Math.abs(root.targetX - root.visualX) < 0.05
                && Math.abs(root.velX) < 0.5
                && Math.abs(root.targetY - root.visualY) < 0.05
                && Math.abs(root.velY) < 0.5
                && Math.abs(root.targetWidth - root.visualWidth) < 0.05
                && Math.abs(root.velWidth) < 0.5
                && Math.abs(root.targetHeight - root.visualHeight) < 0.05
                && Math.abs(root.velHeight) < 0.5
                && root.targetVelX === 0 && root.targetVelY === 0
                && root.targetVelWidth === 0 && root.targetVelHeight === 0) {
            root.snap();
        }
    }

    function syncMotion() {
        if (!root.ready)
            return;
        if (!root.active) {
            root.snap();
            return;
        }
        root.tracking = true;
    }

    Component.onCompleted: {
        root.ready = true;
        root.snap();
    }

    onActiveChanged: root.snap()
    onSectionChanged: root.syncMotion()
    onVerticalBarChanged: root.syncMotion()
    onOuterXChanged: root.syncMotion()
    onOuterYChanged: root.syncMotion()
    onOuterWidthChanged: root.syncMotion()
    onOuterHeightChanged: root.syncMotion()
    onPadChanged: root.syncMotion()
    onThicknessChanged: root.syncMotion()
    onTargetXChanged: root.syncMotion()
    onTargetYChanged: root.syncMotion()
    onTargetWidthChanged: root.syncMotion()
    onTargetHeightChanged: root.syncMotion()

    FrameAnimation {
        running: root.active && root.tracking
        onTriggered: root.step(frameTime)
    }
}
