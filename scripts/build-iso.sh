#!/usr/bin/env bash

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "ERROR: ISO building requires root privileges."
    exit 1
fi

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$PROJECT_ROOT"

command -v mkarchiso >/dev/null || {
    echo "ERROR: ArchISO is not installed."
    exit 1
}

mkdir -p work out

if [[ ! -s "$PROJECT_ROOT/localrepo/catyos.db" ]]; then
    echo "ERROR: Published package repository missing."
    exit 1
fi
bash scripts/prepare-config.sh

echo "Starting CatyOS ISO build..."

mkarchiso -v \
    -C "$PROJECT_ROOT/build/pacman.conf" \
    -w "$PROJECT_ROOT/work" \
    -o "$PROJECT_ROOT/out" \
    "$PROJECT_ROOT/profile"

echo "CatyOS ISO build completed."

ls -lh "$PROJECT_ROOT/out/"
