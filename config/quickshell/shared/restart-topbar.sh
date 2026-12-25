#!/usr/bin/env bash
# Restart the topbar with the renderer required by the saved glass setting.
set -u
pid="$(pgrep -x qs -a | awk '/-c topbar/{print $1; exit}')"
if [ -n "$pid" ]; then
    kill "$pid" 2>/dev/null || true
    sleep 0.25
fi
nohup "$HOME/.config/quickshell/shared/qs-run.sh" -c topbar -d >/dev/null 2>&1 &
