#!/usr/bin/env bash

set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "ERROR: Run this script as a non-root user."
    exit 1
fi

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$(mktemp -d)"

trap 'rm -rf "$BUILD_DIR"' EXIT

mkdir -p "$PROJECT_ROOT/localrepo"

cp -a "$PROJECT_ROOT/packages/calamares/." "$BUILD_DIR/"

cd "$BUILD_DIR"

export CMAKE_BUILD_PARALLEL_LEVEL="${BUILD_JOBS:-2}"
export MAKEFLAGS="-j${BUILD_JOBS:-2}"

echo "Building Calamares..."

makepkg --verifysource
makepkg --cleanbuild --noconfirm

for package in calamares-*.pkg.tar.zst; do
    [[ "$package" == calamares-debug-* ]] && continue
    cp "$package" "$PROJECT_ROOT/localrepo/"
done

echo "Calamares package build completed."
