#!/usr/bin/env bash
# Launch a cyan1de Quickshell config using the low-memory Qt Quick software
# scene graph. Importing GPU/OpenGL pulls the NVIDIA/LLVM/Mesa driver stack
# (~350 MB RSS) into every app process. The threaded render loop is required so
# animations are paced by the monitor's compositor frame callbacks (240/280 Hz
# etc.) instead of the basic loop's fixed ~60 fps timer. When liquid glass is
# enabled, fall back to OpenGL/threaded so the glass ShaderEffect keeps working.
set -u
settings="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/settings.json"
if [ -f "$settings" ] && grep -Eq '"glass"[[:space:]]*:[[:space:]]*true' "$settings"; then
    exec env QSG_RHI_BACKEND=opengl QSG_RENDER_LOOP=threaded qs "$@"
fi
exec env QT_QUICK_BACKEND=software QSG_RHI_BACKEND=software QSG_RENDER_LOOP=threaded qs "$@"
