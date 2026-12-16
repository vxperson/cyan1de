#!/usr/bin/env bash
# Toggle the cyan1de package store. The window is transient and quits on close.
set -u

if qs ipc -c store call store toggle >/dev/null 2>&1; then
    exit 0
fi

env QSG_RENDER_LOOP=threaded qs -c store -n -d >/dev/null 2>&1
