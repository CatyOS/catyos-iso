#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARTWORK="${CATYOS_ARTWORKS_DIR:-$ROOT/../catyos-artworks}"

REVISION="62ef9ad9a5046ff9eca4c5931d2939a8f4ea5f0b"

SOURCE="boot/grub/themes/default"
DEST="$ROOT/profile/grub/theme"

echo "===== CATYOS GRUB ASSET SYNCHRONIZATION ====="

git -C "$ARTWORK" cat-file -e "${REVISION}^{commit}"

TEMP="$(mktemp -d)"
trap 'rm -rf "$TEMP"' EXIT

git -C "$ARTWORK" archive "$REVISION" \
    "$SOURCE" \
    boot/grub/icons/windows.png \
    LICENSE | tar -xf - -C "$TEMP"

THEME="$TEMP/$SOURCE"

echo "===== VALIDATING ORIGINAL ASSETS ====="

for asset in theme.txt border.png cat-art.png unicode.pf2
do
    test -s "$THEME/$asset"
    echo "$asset: PASS"
done

for part in c e ne n nw se s sw w
do
    test -s "$THEME/selection/selected-$part.png"
done

test -s "$TEMP/boot/grub/icons/windows.png"

echo "Selection graphics: PASS"
echo "Windows icon: PASS"

mkdir -p "$DEST/icons"

cp -a "$THEME/." "$DEST/"

install -m644 \
    "$TEMP/boot/grub/icons/windows.png" \
    "$DEST/icons/windows.png"

install -m644 "$TEMP/LICENSE" "$DEST/ARTWORK-LICENSE"

echo "===== VERIFYING ORIGINAL DESIGN ====="

while IFS= read -r -d '' asset
do
    relative="${asset#"$THEME/"}"
    cmp "$asset" "$DEST/$relative"
    echo "$relative: IDENTICAL"
done < <(find "$THEME" -type f -print0)

cmp "$TEMP/boot/grub/icons/windows.png" \
    "$DEST/icons/windows.png"

printf '%s\n' \
    "Repository: CatyOS/catyos-artworks" \
    "Revision: $REVISION" \
    "Source: $SOURCE" \
    "Modifications: None" \
    "Artwork license: CC-BY-SA-4.0" \
    "Third-party font and icon licensing: Pending verification" \
    > "$DEST/ARTWORK-SOURCE"

(
    cd "$DEST"

    find . -type f ! -name SHA256SUMS -print0 |
        sort -z |
        xargs -0 sha256sum > SHA256SUMS

    sha256sum -c SHA256SUMS
)

echo "===== GRUB ASSET SYNCHRONIZATION COMPLETE ====="
