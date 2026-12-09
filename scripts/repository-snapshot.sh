#!/usr/bin/env bash

# SPDX-License-Identifier: MIT
# CatyOS verified build-specific repository snapshots.
#
# Caller must hold the workspace repository lock.

catyos_create_repository_snapshot() (

    set -euo pipefail

    local workspace="${1:?Workspace required}"
    local destination="${2:?Snapshot destination required}"

    local packages="$workspace/catyos-packages"
    local management="$workspace/.catyos-repository"

    local generation source parent temporary

    source "$packages/scripts/repository-manager.sh"

    generation="$(
        python3 "$packages/scripts/repository-transaction.py" \
            resolve-current "$workspace"
    )" || exit 1

    source="$management/generations/$generation"

    test -d "$source"
    test ! -L "$source"

    if [[ -e "$destination" || -L "$destination" ]]; then
        echo "ERROR: Snapshot destination already exists." >&2
        exit 1
    fi

    parent="$(dirname "$destination")"

    test -d "$parent"
    test ! -L "$parent"

    temporary="$(mktemp -d "$parent/.snapshot.XXXXXX")"

    trap 'rm -rf -- "$temporary"' EXIT

    cp -a --reflink=auto --no-preserve=ownership \
        "$source/." "$temporary/"

    catyos_compare_repository_contents \
        "$source" "$temporary" >&2

    local actual

    actual="$(
        catyos_get_repository_generation_id "$temporary"
    )"

    test "$actual" = "$generation"

    python3 "$packages/scripts/validate-repository.py" \
        "$temporary" \
        "$packages/packages/registry.conf" >&2

    python3 - "$temporary" "$destination" <<'PYTHON'
import os
import sys
from pathlib import Path

source = Path(sys.argv[1])
destination = Path(sys.argv[2])

if os.path.lexists(destination):
    raise SystemExit("ERROR: Snapshot destination exists.")

source.rename(destination)
PYTHON

    echo "$generation"

)
