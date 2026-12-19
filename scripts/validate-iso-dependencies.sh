#!/usr/bin/env bash

set -Eeuo pipefail

trap 'echo "ERROR: Dependency validation failed at line $LINENO" >&2' ERR

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

SESSION_DIR=""

for ARG in "$@"; do

    if [[ -d "$ARG" && -s "$ARG/pacman.conf" ]]; then
        SESSION_DIR="$ARG"
        break
    fi

    if [[ -f "$ARG" && "$(basename "$ARG")" = pacman.conf ]]; then
        SESSION_DIR="$(dirname "$ARG")"
        break
    fi

done

if [[ -z "$SESSION_DIR" ]]; then
    echo "ERROR: Prepared ISO session configuration not found."
    exit 1
fi

source "$PROJECT_ROOT/scripts/iso-session-manager.sh"

catyos_validate_iso_session "$PROJECT_ROOT" "$SESSION_DIR"

CONFIG="$SESSION_DIR/pacman.conf"

MANIFEST="$PROJECT_ROOT/profile/packages.x86_64"

test -s "$CONFIG"
test -s "$MANIFEST"

echo "===== VALIDATING ISO DEPENDENCIES ====="

awk '
    /^\[/ { active = ($0 == "[catyos]") }
    active && /^SigLevel[[:space:]]*=/ {
        if ($0 ~ /Required/ && $0 ~ /TrustedOnly/) {
            valid = 1
        }
    }
    END { exit !valid }
' "$CONFIG"

echo "PASS: Required trusted signatures retained."

TMP="$(mktemp -d)"

trap 'rm -rf -- "$TMP"' EXIT

mkdir -p "$TMP/root" "$TMP/db"

PACMAN=(
    pacman
    --config "$CONFIG"
    --root "$TMP/root"
    --dbpath "$TMP/db"
    --logfile "$TMP/pacman.log"
)

echo "===== SYNCHRONIZING APPROVED REPOSITORIES ====="

"${PACMAN[@]}" -Sy --noconfirm

mapfile -t PACKAGES < <(
    awk '
        /^[[:space:]]*#/ {next}
        NF {print $1}
    ' "$MANIFEST"
)

echo "===== RESOLVING COMPLETE PACKAGE MANIFEST ====="

"${PACMAN[@]}" \
    -Sp \
    --noconfirm \
    --print-format '%n' \
    "${PACKAGES[@]}" > "$TMP/resolved.txt"

for PACKAGE in \
    plasma-desktop \
    plasma-workspace \
    firefox \
    zram-generator \
    calamares \
    github-cli \
    flatpak
do
    grep -Fxq "$PACKAGE" "$TMP/resolved.txt"

    echo "PASS: $PACKAGE"
done

for PACKAGE in \
    cloud-init \
    archinstall \
    plasma-meta \
    github-desktop-bin \
    ttf-jetbrains-mono-nerd
do
    if grep -Fxq "$PACKAGE" "$TMP/resolved.txt"; then
        echo "ERROR: Excluded package resolved: $PACKAGE"
        exit 1
    fi
done

echo "Resolved packages: $(wc -l < "$TMP/resolved.txt")"

echo "===== ISO DEPENDENCY PREFLIGHT PASSED ====="
