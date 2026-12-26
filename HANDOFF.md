# Handoff (2026-12-26)

## Fixed
- Wi-Fi popup header icon off-centre in its M3E shape (`shared/PixelGlyph.qml`, plus a 1px nudge in `NetworkPopup.qml`). Confirmed on screen.
- M3E toggle knobs started moving about 320ms late: the spring restarted while the knob width animated (topbar, Settings, Store).
- Settings and Store toggles went square for a moment on click: radius overshoot from 999.

## Still to check
- Click the toggles in the topbar, Settings and Store. The square-corner fix has not been checked on screen.
- Topbar toggles did not show square corners in a test render, so they were not changed for that.
- `PixelGlyph` is shared, so other wide icons now sit a few pixels further left.

## Run it on another machine
From the repo root, after `git pull`:

    cd config/quickshell
    for f in shared/PixelGlyph.qml shared/M3IconBadge.qml settings/ToggleRow.qml store/SettingToggle.qml \
             topbar/components/NetworkPopup.qml topbar/components/ToggleSwitch.qml; do
        cp "$f" ~/.config/quickshell/"$f"
    done
    bash ~/.config/quickshell/shared/restart-topbar.sh

This assumes the installed config there is at v0.4.20. Reopen Settings and Store if they are running.
