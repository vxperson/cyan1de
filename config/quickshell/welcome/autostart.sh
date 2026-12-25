#!/usr/bin/env bash
# Launch the first-run welcome guide only when it has not been dismissed.
# The guide is a transient Quickshell process and exits when closed.
if python3 - <<'WELCOMECHECK' 2>/dev/null
import json, os, sys
try:
    with open(os.path.expanduser("~/.config/quickshell/welcome.json")) as f:
        data = json.load(f)
    sys.exit(0 if data.get("disabled") is True else 1)
except Exception:
    sys.exit(1)
WELCOMECHECK
then
    exit 0
fi

exec "$HOME/.config/quickshell/shared/qs-run.sh" -c welcome -n -d >/dev/null 2>&1
