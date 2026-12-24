#!/usr/bin/env bash
# Toggle/open cyan1de Files. An optional argument opens a file or folder.
set -u

if [ "${1:-}" != "" ]; then
    if qs ipc -c files call files openPath "$1" >/dev/null 2>&1; then
        exit 0
    fi
    export CYAN_FILES_START="$1"
fi

if qs ipc -c files call files toggle >/dev/null 2>&1; then
    exit 0
fi

env QSG_RENDER_LOOP=threaded qs -c files -n -d >/dev/null 2>&1
