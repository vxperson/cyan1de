#!/usr/bin/env bash
# Open a new cyan1de Files window. An optional argument opens a file or folder.
set -u

if [ "${1:-}" != "" ]; then
    export CYAN_FILES_START="$1"
else
    unset CYAN_FILES_START
fi

env QSG_RENDER_LOOP=threaded qs -c files -d >/dev/null 2>&1
