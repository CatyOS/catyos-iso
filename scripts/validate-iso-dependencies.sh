#!/usr/bin/env bash

set -euo pipefail

CONFIG="$1"
REPO="$2"
MANIFEST="$3"

TMP=$(mktemp -d /tmp/catyos-preflight.XXXXXX)
trap 'rm -rf -- "$TMP"' EXIT

echo "===== VALIDATING ISO DEPENDENCIES ====="

mkdir -p "$TMP/root" "$TMP/db/local" "$TMP/db/sync"

for repo in core extra; do
    cp -L "/var/lib/pacman/sync/$repo.db" "$TMP/db/sync/"

    if test -f "/var/lib/pacman/sync/$repo.db.sig"; then
        cp -L "/var/lib/pacman/sync/$repo.db.sig" "$TMP/db/sync/"
    fi
done

test -s "$REPO/catyos.db"
test -s "$REPO/catyos.db.sig"

cp -L "$REPO/catyos.db" "$TMP/db/sync/"
cp -L "$REPO/catyos.db.sig" "$TMP/db/sync/"

mapfile -t PACKAGES < <(
    awk '
        /^[[:space:]]*#/ {next}
        NF {print $1}
    ' "$MANIFEST"
)

echo "Requested packages: ${#PACKAGES[@]}"

pacman \
    --config "$CONFIG" \
    --root "$TMP/root" \
    --dbpath "$TMP/db" \
    -Sp \
    --noconfirm \
    --print-format '%n' \
    "${PACKAGES[@]}" > "$TMP/resolved-packages.txt"

echo "Resolved package entries: $(wc -l < "$TMP/resolved-packages.txt")"

grep -Fxq zram-generator "$TMP/resolved-packages.txt"

echo "===== ISO DEPENDENCY VALIDATION PASSED ====="
