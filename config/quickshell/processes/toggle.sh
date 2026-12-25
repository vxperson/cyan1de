#!/usr/bin/env bash
# Open/focus the cyan1de Processes window.
set -u

if qs ipc -c processes call processes open >/dev/null 2>&1; then
    exit 0
fi

"$HOME/.config/quickshell/shared/qs-run.sh" -c processes -n -d >/dev/null 2>&1