#!/usr/bin/env bash
# Toggle the cyan1de welcome guide. Launched on demand; closing it quits.
if qs ipc -c welcome call welcome toggle >/dev/null 2>&1; then
    exit 0
fi

"$HOME/.config/quickshell/shared/qs-run.sh" -c welcome -n -d >/dev/null 2>&1
