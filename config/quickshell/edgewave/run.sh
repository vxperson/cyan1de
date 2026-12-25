#!/usr/bin/env bash
# OpenGL shader overlay process for the M3 Expressive beat edge waves.
# Spawned on demand by the software-rendered topbar (ShaderEffect is not
# available in Qt Quick's software scene graph). Exits when the topbar stops
# it or when its parent process disappears.
set -u
cfg="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/edgewave"
export CYAN_EDGE_PARENT="$PPID"
exec env -u QT_QUICK_BACKEND QSG_RHI_BACKEND=opengl QSG_RENDER_LOOP=threaded \
    qs -p "$cfg"
