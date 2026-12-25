#!/usr/bin/env bash
# Return a cached, screen-sized copy of the wallpaper for one output.
# Decoding/scaling a large 4K wallpaper per screen costs tens of megabytes in
# the Quickshell process; a one-time ffmpeg resize keeps the live renderer at
# screen resolution and lets Qt draw it 1:1.
set -u

src="${1:-}"
w="${2:-0}"
h="${3:-0}"
mode="${4:-crop}"
bg="${5:-000000}"
bg="${bg#\#}"

if [ -z "$src" ] || [ ! -f "$src" ] || [ "$w" -le 0 ] || [ "$h" -le 0 ]; then
    exit 1
fi

stamp="$(stat -c '%Y-%s' "$src" 2>/dev/null || echo 0)"
key="$(printf '%s|%s|%s|%s|%s|%s' "$src" "$stamp" "$w" "$h" "$mode" "$bg" | md5sum | awk '{print $1}')"
dir="${XDG_CACHE_HOME:-$HOME/.cache}/cyan1de/wallpapers"
out="$dir/${key}.png"

if [ ! -s "$out" ]; then
    mkdir -p "$dir"
    tmp="$dir/.${key}.tmp.$$.png"
    case "$mode" in
        crop)
            vf="scale=${w}:${h}:force_original_aspect_ratio=increase,crop=${w}:${h}"
            ;;
        fit)
            vf="scale=${w}:${h}:force_original_aspect_ratio=decrease,pad=${w}:${h}:(ow-iw)/2:(oh-ih)/2:color=${bg}"
            ;;
        *)
            vf="scale=${w}:${h}"
            ;;
    esac
    if command -v ffmpeg >/dev/null 2>&1 \
        && ffmpeg -hide_banner -loglevel error -y -i "$src" -vf "$vf" \
            -frames:v 1 -update 1 "$tmp" >/dev/null 2>&1; then
        mv -f "$tmp" "$out"
    fi
    rm -f "$tmp"
fi

if [ -s "$out" ]; then
    printf '%s\n' "$out"
else
    exit 1
fi
