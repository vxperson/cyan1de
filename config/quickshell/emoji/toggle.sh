#!/usr/bin/env bash
# Toggle the Quickshell emoji picker. Launched on demand; closing it quits.
if qs ipc -c emoji call emoji toggle >/dev/null 2>&1; then
    exit 0
fi

env QSG_RENDER_LOOP=threaded qs -c emoji -n -d >/dev/null 2>&1
