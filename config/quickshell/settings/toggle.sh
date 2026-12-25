#!/usr/bin/env bash
# Toggle Quickshell Settings. The window is transient: closing it quits the process.
if qs ipc -c settings call settings toggle >/dev/null 2>&1; then
    exit 0
fi

"$HOME/.config/quickshell/shared/qs-run.sh" -c settings -n -d >/dev/null 2>&1
