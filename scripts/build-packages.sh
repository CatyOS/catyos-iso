#!/usr/bin/env bash

set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "ERROR: Run this script as a non-root user."
    exit 1
fi

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

source "$PROJECT_ROOT/scripts/package-registry.sh"
load_registry

if [[ $# -gt 0 ]]; then
    TARGETS=("$@")
else
    TARGETS=("${REGISTERED_PACKAGES[@]}")
fi

for name in "${TARGETS[@]}"; do
    if ! is_registered "$name"; then
        echo "ERROR: Unregistered package: $name"
        exit 1
    fi
done

BUILD_DIR="$(mktemp -d)"
trap 'rm -rf "$BUILD_DIR"' EXIT

mkdir -p "$PROJECT_ROOT/localrepo"

export CMAKE_BUILD_PARALLEL_LEVEL="${BUILD_JOBS:-2}"
export MAKEFLAGS="-j${BUILD_JOBS:-2}"

for name in "${TARGETS[@]}"; do
    echo "Building $name..."

    mkdir -p "$BUILD_DIR/$name"
    cp -a "$PROJECT_ROOT/packages/$name/." "$BUILD_DIR/$name/"

    cd "$BUILD_DIR/$name"

    makepkg --verifysource
    makepkg --cleanbuild --noconfirm

    find_package_artifacts "$name" "$PWD"

    if [[ ${#PACKAGE_ARTIFACTS[@]} -ne 1 ]]; then
        echo "ERROR: Unexpected build artifacts for $name"
        exit 1
    fi

    new_package="${PACKAGE_ARTIFACTS[0]}"
    destination="$PROJECT_ROOT/localrepo/${new_package##*/}"

    find_package_artifacts "$name" "$PROJECT_ROOT/localrepo"
    old_packages=("${PACKAGE_ARTIFACTS[@]}")

    cp "$new_package" "$destination.tmp"
    mv -f "$destination.tmp" "$destination"

    for old_package in "${old_packages[@]}"; do
        if [[ "$old_package" != "$destination" ]]; then
            rm -f -- "$old_package"
        fi
    done

    echo "$name package build completed."
done

echo "All selected packages built successfully."
