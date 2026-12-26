#!/usr/bin/env bash
# Start the cyan1de password prompt for actions that need root. hyprpolkitagent
# stays installed as the fallback: only one agent can hold the session.
set -u
# Its service starts with graphical-session.target, which can come after this
# script, so stopping is not enough: mask it until reboot.
systemctl --user mask --runtime --now hyprpolkitagent >/dev/null 2>&1
"$HOME/.config/quickshell/shared/qs-run.sh" -c polkit -n -d >/dev/null 2>&1
# -d succeeds even when the config fails to load, so look for the process.
sleep 3
pgrep -u "$(id -u)" -f '^qs -c polkit( |$)' >/dev/null || {
    systemctl --user unmask --runtime hyprpolkitagent
    systemctl --user start hyprpolkitagent
}
