#!/usr/bin/env bash
# Toggle the warm launcher hosted in the persistent topbar process. No QML or
# desktop entries are re-parsed on SUPER+SPACE; only visibility/focus flips.
if qs ipc -c topbar call launcher toggle >/dev/null 2>&1; then
    exit 0
fi

# Recovery path if the topbar process is not running at all.
"$HOME/.config/quickshell/shared/qs-run.sh" -c topbar -n -d >/dev/null 2>&1
for _ in $(seq 1 20); do
    sleep 0.05
    if qs ipc -c topbar call launcher toggle >/dev/null 2>&1; then
        exit 0
    fi
done
exit 1
