#!/bin/sh
# Lightweight artwork cache helper for MediaControls.qml.
# Usage:
#   artwork-cache.sh url <artUrl> <trackTitle> <trackArtist>
#   artwork-cache.sh search <trackTitle> <trackArtist> [artUrl]
# Cached files are keyed by a SHA-256 of "trackTitle|trackArtist|artUrl" in
# /tmp/cyan1de_media_art/ so switching tracks never reuses a stale filename.

set -u

mode="${1:-}"
[ $# -gt 0 ] && shift

dir="/tmp/cyan1de_media_art"
mkdir -p "$dir" || exit 1

hash_key() {
    printf '%s' "$1" | sha256sum | awk '{print $1}'
}

prune_old() {
    keep="${1:-}"
    if [ -n "$keep" ]; then
        find "$dir" -maxdepth 1 -type f -mmin +30 \
            ! -name "$keep" ! -name '.*' -delete 2>/dev/null || true
    else
        find "$dir" -maxdepth 1 -type f -mmin +30 \
            ! -name '.*' -delete 2>/dev/null || true
    fi
}

download() {
    url="$1"
    dest="$2"
    tmp="$dir/.$(basename "$dest").$$.tmp"
    if curl -fsSL --connect-timeout 8 --max-time 25 \
        -A "Mozilla/5.0 (X11; Linux x86_64) cyan1de" \
        -o "$tmp" "$url" 2>/dev/null && [ -s "$tmp" ]; then
        mv -f "$tmp" "$dest"
        return 0
    fi
    rm -f "$tmp"
    return 1
}

if [ "$mode" = "url" ]; then
    url="${1:-}"
    title="${2:-}"
    artist="${3:-}"
    [ -n "$url" ] || exit 1
    hash="$(hash_key "$title|$artist|$url")"
    lower="$(printf '%s' "$url" | tr '[:upper:]' '[:lower:]')"
    case "$lower" in
        *.png*) ext="png" ;;
        *.webp*) ext="webp" ;;
        *.gif*) ext="gif" ;;
        *.bmp*) ext="bmp" ;;
        *) ext="jpg" ;;
    esac
    file="$dir/$hash.$ext"
    if [ -s "$file" ]; then
        prune_old "$(basename "$file")"
        printf '%s\n' "$file"
        exit 0
    fi
    if download "$url" "$file"; then
        prune_old "$(basename "$file")"
        printf '%s\n' "$file"
        exit 0
    fi
    exit 1
fi

if [ "$mode" = "search" ]; then
    title="${1:-}"
    artist="${2:-}"
    art_url="${3:-}"
    [ -n "$title" ] || exit 1
    hash="$(hash_key "$title|$artist|$art_url")"
    file="$dir/$hash.jpg"
    if [ -s "$file" ]; then
        prune_old "$(basename "$file")"
        printf '%s\n' "$file"
        exit 0
    fi
    term="$title"
    [ -n "$artist" ] && term="$title $artist"
    json_tmp="$dir/.itunes.$hash.$$.json"
    if ! curl -fsSL --connect-timeout 8 --max-time 15 \
        -G "https://itunes.apple.com/search" \
        --data-urlencode "term=$term" \
        --data-urlencode "entity=song" \
        --data-urlencode "media=music" \
        --data-urlencode "limit=1" \
        -o "$json_tmp" 2>/dev/null; then
        rm -f "$json_tmp"
        exit 1
    fi
    artwork="$(python3 - "$json_tmp" <<'PY' 2>/dev/null
import json, sys
try:
    data = json.load(open(sys.argv[1]))
    results = data.get("results") or []
    if results:
        print(results[0].get("artworkUrl100")
              or results[0].get("artworkUrl60") or "")
except Exception:
    pass
PY
)"
    rm -f "$json_tmp"
    [ -n "$artwork" ] || exit 1
    artwork="$(printf '%s' "$artwork" | sed 's/100x100bb/300x300bb/; s/60x60bb/300x300bb/')"
    if download "$artwork" "$file"; then
        prune_old "$(basename "$file")"
        printf '%s\n' "$file"
        exit 0
    fi
    exit 1
fi

exit 1
