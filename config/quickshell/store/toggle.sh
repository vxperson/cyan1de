#!/usr/bin/env bash
# Open/focus the cyan1de package store window.
set -u

if qs ipc -c store call store open >/dev/null 2>&1; then
    exit 0
fi

env QSG_RENDER_LOOP=threaded qs -c store -n -d >/dev/null 2>&1
