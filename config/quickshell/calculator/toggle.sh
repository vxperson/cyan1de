#!/usr/bin/env bash
# Open/focus cyan1de Calculator.
set -u

if qs ipc -c calculator call calc open >/dev/null 2>&1; then
    exit 0
fi

"$HOME/.config/quickshell/shared/qs-run.sh" -c calculator -n -d >/dev/null 2>&1
