#!/usr/bin/env bash
# Open a new cyan1de Files window. An optional path or file:// URI opens it.
set -u

target="${1:-}"
if [ -n "$target" ]; then
    if [[ "$target" == file://* ]]; then
        target="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.unquote(urllib.parse.urlparse(sys.argv[1]).path))' "$target")"
    fi
    export CYAN_FILES_START="$target"
else
    unset CYAN_FILES_START
fi

"$HOME/.config/quickshell/shared/qs-run.sh" -c files -d >/dev/null 2>&1
