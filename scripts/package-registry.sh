#!/usr/bin/env bash

load_registry() {
    local registry="$PROJECT_ROOT/packages/registry.conf"
    local name

    REGISTERED_PACKAGES=()

    if [[ ! -f "$registry" ]]; then
        echo "ERROR: Package registry not found." >&2
        return 1
    fi

    while IFS= read -r name || [[ -n "$name" ]]; do
        [[ -z "$name" || "$name" == \#* ]] && continue

        if [[ ! "$name" =~ ^[a-z0-9][a-z0-9+._-]*$ ]]; then
            echo "ERROR: Invalid package name: $name" >&2
            return 1
        fi

        if is_registered "$name"; then
            echo "ERROR: Duplicate registry entry: $name" >&2
            return 1
        fi

        if [[ ! -f "$PROJECT_ROOT/packages/$name/PKGBUILD" ]]; then
            echo "ERROR: Missing PKGBUILD for $name" >&2
            return 1
        fi

        REGISTERED_PACKAGES+=("$name")
    done < "$registry"

    if [[ ${#REGISTERED_PACKAGES[@]} -eq 0 ]]; then
        echo "ERROR: Package registry is empty." >&2
        return 1
    fi
}

is_registered() {
    local name
    for name in "${REGISTERED_PACKAGES[@]}"; do
        [[ "$name" == "$1" ]] && return 0
    done
    return 1
}

find_package_artifacts() {
    local name="$1"
    local directory="$2"
    local file filename remainder
    local -a candidates

    PACKAGE_ARTIFACTS=()

    shopt -s nullglob
    candidates=("$directory/$name"-*.pkg.tar.zst)

    for file in "${candidates[@]}"; do
        filename="${file##*/}"
        remainder="${filename#"$name"-}"

        # Match pkgver-pkgrel-architecture.
        # Excludes debug and unrelated subpackages.
        if [[ "$remainder" =~ ^[^-]+-[^-]+-(x86_64|any)\.pkg\.tar\.zst$ ]]; then
            PACKAGE_ARTIFACTS+=("$file")
        fi
    done
}

collect_packages() {
    local name
    COMPILED_PACKAGES=()

    for name in "${REGISTERED_PACKAGES[@]}"; do
        find_package_artifacts "$name" "$PROJECT_ROOT/localrepo"

        if [[ ${#PACKAGE_ARTIFACTS[@]} -ne 1 ]]; then
            echo "ERROR: Expected exactly one compiled package for $name" >&2
            return 1
        fi

        COMPILED_PACKAGES+=("${PACKAGE_ARTIFACTS[0]}")
    done
}
