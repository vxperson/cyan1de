#!/usr/bin/env bash
# sudo askpass helper for cyan1de fingerprint authorization. The helper passes
# only a private temporary file path in the environment; the secret itself
# never appears in argv or process titles.
set -u

file="${CYAN1DE_FP_ASKPASS_FILE:-}"
[ -n "$file" ] && [ -r "$file" ] || exit 1

IFS= read -r password < "$file" || true
printf '%s\n' "$password"
