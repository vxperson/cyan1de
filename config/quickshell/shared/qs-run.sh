#!/usr/bin/env bash
# Launch a cyan1de Quickshell config using the low-memory Qt Quick software
# scene graph. Importing GPU/OpenGL pulls the NVIDIA/LLVM/Mesa driver stack
# (~350 MB RSS) into every app process. The threaded render loop is required so
# animations are paced by the monitor's compositor frame callbacks (240/280 Hz
# etc.) instead of the basic loop's fixed ~60 fps timer. When liquid glass is
# enabled, fall back to OpenGL/threaded so the glass ShaderEffect keeps working.
# Files also uses OpenGL because QtMultimedia's VideoOutput cannot paint video
# frames with the Qt Quick software scene graph; other apps stay software-only.
set -u
settings="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/settings.json"
want_gl=0
if [ -f "$settings" ] && grep -Eq '"glass"[[:space:]]*:[[:space:]]*true' "$settings"; then
    want_gl=1
fi
args=("$@")
for ((i = 0; i < ${#args[@]}; i++)); do
    case "${args[i]}" in
        -c|--config)
            if [ "${args[i + 1]:-}" = "files" ]; then
                want_gl=1
            fi
            ;;
        --config=files)
            want_gl=1
            ;;
    esac
done
if [ "$want_gl" -eq 1 ]; then
    exec env -u QT_QUICK_BACKEND QSG_RHI_BACKEND=opengl QSG_RENDER_LOOP=threaded qs "$@"
fi
exec env QT_QUICK_BACKEND=software QSG_RHI_BACKEND=software QSG_RENDER_LOOP=threaded qs "$@"
