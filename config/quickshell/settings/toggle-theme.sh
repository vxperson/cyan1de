#!/usr/bin/env bash
# Toggle light/dark mode without keeping the Settings window resident. If
# Settings is currently open, use its IPC so its in-memory state stays in sync.
set -u

if qs ipc -c settings call settings toggleTheme >/dev/null 2>&1; then
    exit 0
fi

python3 - <<'THEMEPY'
import json
import os
import re
import subprocess

home = os.path.expanduser("~")
path = os.path.join(home, ".config/quickshell/settings.json")
try:
    with open(path) as f:
        data = json.load(f)
except Exception:
    raise SystemExit(1)

current = "light" if data.get("themeMode") == "light" else "dark"
next_mode = "dark" if current == "light" else "light"

theme_colors = data.get("themeColors")
if not isinstance(theme_colors, dict):
    theme_colors = {}
data["themeColors"] = theme_colors

bar = data.get("bar")
if not isinstance(bar, dict):
    bar = {}
data["bar"] = bar

def palette(mode):
    item = theme_colors.get(mode)
    if not isinstance(item, dict):
        item = {}
    defaults = {
        "dark": {"surface": "#11141b", "pill": "#121722"},
        "light": {"surface": "#f5f6f8", "pill": "#ffffff"},
    }[mode]
    return {
        "surface": str(item.get("surface") or defaults["surface"]),
        "pill": str(item.get("pill") or defaults["pill"]),
    }

old_palette = palette(current)
old_palette["surface"] = str(bar.get("surface") or old_palette["surface"])
old_palette["pill"] = str(bar.get("pill") or old_palette["pill"])
theme_colors[current] = old_palette

new_palette = palette(next_mode)
data["themeMode"] = next_mode
bar["surface"] = new_palette["surface"]
bar["pill"] = new_palette["pill"]

with open(path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")

accent = str(bar.get("accent") or "#7cc7f5")
helper = os.path.join(home, ".config/quickshell/settings/apply-gtk-accent.sh")

# Keep the generated autostart helper line in sync, matching Settings > Apply.
# Leave unrelated entries (for example another user's home path) untouched.
autostart = os.path.join(home, ".config/hypr/hyprland/autostart.lua")
try:
    with open(autostart) as f:
        lines = f.read().splitlines()
    changed = False
    pattern = re.compile(
        r"(apply-gtk-accent\.sh\s+)(['\"]?)#[0-9a-fA-F]{6}(['\"]?)(\s+)(['\"]?)(?:dark|light)(['\"]?)")
    for i, line in enumerate(lines):
        if helper not in line and "~/.config/quickshell/settings/apply-gtk-accent.sh" not in line:
            continue
        def repl(match):
            q1 = match.group(2) or "'"
            q2 = match.group(3) or q1
            q3 = match.group(5) or "'"
            q4 = match.group(6) or q3
            return match.group(1) + q1 + accent + q2 + match.group(4) + q3 + next_mode + q4
        updated = pattern.sub(repl, line)
        if updated != line:
            lines[i] = updated
            changed = True
    if changed:
        with open(autostart, "w") as f:
            f.write("\n".join(lines) + "\n")
except Exception:
    pass

if os.path.exists(helper):
    try:
        subprocess.Popen([helper, accent, next_mode], stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
    except Exception:
        pass
THEMEPY
