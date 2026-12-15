#!/usr/bin/env bash
# Toggle the cyan1de package store, starting its Quickshell daemon on first
# use. The store keeps running after the window closes so reopening is instant.
set -u

if qs ipc -c store call store toggle >/dev/null 2>&1; then
    exit 0
fi

env QSG_RENDER_LOOP=threaded qs -c store -d >/dev/null 2>&1

for _ in $(seq 1 20); do
    sleep 0.1
    if qs ipc -c store call store toggle >/dev/null 2>&1; then
        exit 0
    fi
done

exit 1
