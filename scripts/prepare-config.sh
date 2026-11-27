#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$PROJECT_ROOT/localrepo"
BUILD_DIR="$PROJECT_ROOT/build"

mkdir -p "$BUILD_DIR"

if [[ ! -s "$REPO_DIR/catyos.db" ]]; then
    echo "ERROR: CatyOS repository database not found."
    exit 1
fi

cp "$PROJECT_ROOT/profile/pacman.conf" \
   "$BUILD_DIR/pacman.conf"

sed -i "/^\[options\]$/a GPGDir = /etc/pacman.d/gnupg/" "$BUILD_DIR/pacman.conf"

cat >> "$BUILD_DIR/pacman.conf" <<CONFIG

# CatyOS custom packages
[catyos]
SigLevel = Required DatabaseOptional
Server = file://$REPO_DIR
CONFIG

echo "CatyOS build configuration generated:"
echo "$BUILD_DIR/pacman.conf"
