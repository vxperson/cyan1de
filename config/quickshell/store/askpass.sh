#!/usr/bin/env bash
# sudo askpass helper for password-mode package actions. The store writes the
# password to a private temporary file and passes only its path in the
# environment; the secret never appears in argv or process titles.
set -u

file="${CYAN1DE_STORE_ASKPASS_FILE:-}"
[ -n "$file" ] && [ -r "$file" ] || exit 1

IFS= read -r password < "$file" || true
printf '%s\n' "$password"
