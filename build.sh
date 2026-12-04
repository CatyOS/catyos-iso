#!/usr/bin/env bash

set -euo pipefail

# Standardized host preflight.
PREFLIGHT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$PREFLIGHT_ROOT/scripts/host-preflight.sh"
catyos_host_preflight rootful || exit 1


# Enforce pinned build environment.
(
    set -euo pipefail

    CATYOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

    IMAGE_LOCK="$CATYOS_ROOT/config/container-image.lock"

    if [[ ! -r "$IMAGE_LOCK" ]]; then
        echo "ERROR: Container image lock missing." >&2
        exit 1
    fi

    EXPECTED_IMAGE="$(cat "$IMAGE_LOCK")"

    if [[ ! "$EXPECTED_IMAGE" =~ ^quay\.io/toolbx/arch-toolbox@sha256:[a-f0-9]{64}$ ]]; then
        echo "ERROR: Invalid container image lock." >&2
        exit 1
    fi

    source "$CATYOS_ROOT/scripts/container-manager.sh"

    if ! sudo podman container exists "catyos-builder"; then
        echo "ERROR: Required builder does not exist." >&2
        echo "Run the corresponding setup.sh first." >&2
        exit 1
    fi

    catyos_verify_container_image \
        "catyos-builder" "$EXPECTED_IMAGE" sudo podman || exit 1
) || exit 1


PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONTAINER_NAME="catyos-builder"

cd "$PROJECT_ROOT"

echo "================================"
echo "      CatyOS Build System"
echo "================================"

if ! command -v podman >/dev/null; then
    echo "ERROR: Podman is not installed."
    exit 1
fi

if ! sudo podman container exists "$CONTAINER_NAME"; then
    echo "ERROR: ISO builder container does not exist."
    exit 1
fi

SHARED_REPO="$(dirname "$PROJECT_ROOT")/localrepo"

test -d "$SHARED_REPO"

exec 9>"$SHARED_REPO/.build.lock"
# Bounded repository lock acquisition.
LOCK_TIMEOUT="${CATYOS_LOCK_TIMEOUT:-120}"

if [[ ! "$LOCK_TIMEOUT" =~ ^[1-9][0-9]*$ ]]; then
    echo "ERROR: Invalid CATYOS_LOCK_TIMEOUT." >&2
    exit 1
fi

echo "Acquiring shared CatyOS repository lock..."

if ! flock -x -w "$LOCK_TIMEOUT" 9; then
    echo "ERROR: Unable to acquire repository lock." >&2
    echo "Another build or container may hold the lock." >&2
    echo "Inspect active locks using lslocks." >&2
    exit 1
fi

echo "Repository lock acquired: PASS"

# Verify committed repository generation.

TRANSACTION_MANAGER="$(dirname "$PROJECT_ROOT")/catyos-packages/scripts/repository-transaction.py"

test -f "$TRANSACTION_MANAGER" || {
    echo "ERROR: Repository transaction manager missing." >&2
    exit 1
}

python3 "$TRANSACTION_MANAGER" verify-current \
    "$(dirname "$PROJECT_ROOT")" || exit 1

# Reject unfinished repository transactions.

TRANSACTION_JOURNAL="$(dirname "$PROJECT_ROOT")/.catyos-repository/transaction.json"

if [[ -e "$TRANSACTION_JOURNAL" || -L "$TRANSACTION_JOURNAL" ]]; then
    echo "ERROR: Unfinished repository transaction detected." >&2
    echo "Repository recovery is required before ISO generation." >&2
    exit 1
fi


if [[ ! -s "$SHARED_REPO/catyos.db" ]]; then
    echo "ERROR: Shared repository is not published."
    echo "Run ../catyos-packages/publish.sh first."
    exit 1
fi

if [[ ! -s "$PROJECT_ROOT/localrepo/catyos.db" ]]; then
    echo "ERROR: ISO repository is not synchronized."
    exit 1
fi

if ! diff -qr --exclude=.build.lock     "$SHARED_REPO" "$PROJECT_ROOT/localrepo"; then
    echo "ERROR: Package repositories differ."
    echo "Run ../catyos-packages/publish.sh first."
    exit 1
fi

# Standardized container lifecycle.
LIFECYCLE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$LIFECYCLE_ROOT/scripts/container-manager.sh"
LIFECYCLE_IMAGE="$(cat "$LIFECYCLE_ROOT/config/container-image.lock")"
catyos_ensure_container_running \
    "$CONTAINER_NAME" "$LIFECYCLE_IMAGE" sudo podman || exit 1

# Enforce builder initialization readiness.
(
    READINESS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 1

    source "$READINESS_ROOT"/scripts/initialization-manager.sh || exit 1

    catyos_require_builder_ready \
        "catyos-builder" \
        "$READINESS_ROOT" \
        sudo podman || exit 1
) || exit 1

# Enforce approved dependency baseline.
(
    set -euo pipefail

    DEPENDENCY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 1

    source "$DEPENDENCY_ROOT/scripts/dependency-manager.sh" || exit 1

    catyos_manage_dependencies \
        --check "catyos-builder" \
        "$DEPENDENCY_ROOT/config/dependencies.lock" \
        sudo podman || exit 1

    echo "Approved dependency baseline verified."
) || exit 1


# Explicit ISO artifact identification.

(
    set -euo pipefail

    BUILD_LOG="$(mktemp)"

    trap 'rm -f -- "$BUILD_LOG"' EXIT

    sudo podman exec \
        --workdir /workspace \
        "$CONTAINER_NAME" \
        /bin/bash /workspace/scripts/build-iso.sh \
        2>&1 | tee "$BUILD_LOG"

    ARTIFACT_NAME="$(
        python3 - "$BUILD_LOG" <<'PYARTIFACT'
import re
import sys
from pathlib import Path

text = Path(sys.argv[1]).read_text(errors="replace")

matches = re.findall(
    r"(?m)^CATYOS_BUILD_ARTIFACT="
    r"(catyos-\d{4}\.\d{2}\.\d{2}-x86_64-"
    r"\d{8}T\d{6}Z-[A-Za-z0-9]{8}\.iso)$",
    text
)

if len(matches) != 1:
    raise SystemExit("ERROR: Expected exactly one build artifact.")

print(matches[0])
PYARTIFACT
    )" || exit 1

    python3 "$PROJECT_ROOT/scripts/build-manifest.py" \
        "$(dirname "$PROJECT_ROOT")" \
        "$PROJECT_ROOT/out/$ARTIFACT_NAME" || exit 1

) || exit 1

# Preserve ISO build Pacman cache.

source "$PROJECT_ROOT/scripts/cache-incremental.sh" || exit 1

echo "===== PRESERVING ISO PACKAGE CACHE ====="

source "$PROJECT_ROOT/scripts/cache-manager.sh" || exit 1

if ! catyos_export_pacman_cache_incremental \
    "$CONTAINER_NAME" \
    "$(dirname "$PROJECT_ROOT")" \
    iso-builder \
    sudo podman
then
    echo "WARNING: ISO package cache preservation failed." >&2
    echo "Generated ISO artifacts remain available." >&2
fi

echo "Build artifacts available in:"
echo "$PROJECT_ROOT/out/"
