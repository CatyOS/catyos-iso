#!/usr/bin/env bash

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "ERROR: Run inside the root ISO builder." >&2
    exit 1
fi

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PUBLIC="$PROJECT_ROOT/config/catyos-production.gpg"

EXPECTED="93A1C5428D6B6008F51897C300564FF576BC0618"

test -s "$PUBLIC"

KEY_INFO="$(gpg --batch --with-colons --show-keys "$PUBLIC")"

ACTUAL="$(awk -F: '$1=="fpr" && !found {print $10; found=1}' <<< "$KEY_INFO")"

COUNT="$(awk -F: '$1=="pub" {n++} END {print n+0}' <<< "$KEY_INFO")"

test "$COUNT" -eq 1
test "$ACTUAL" = "$EXPECTED"

if grep -q '^sec:' <<< "$KEY_INFO"; then
    echo "ERROR: Unexpected secret key material." >&2
    exit 1
fi

pacman-key --init
pacman-key --add "$PUBLIC"
pacman-key --lsign-key "$EXPECTED"

echo "Production signing trust initialization: PASS"
