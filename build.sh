#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONTAINER_NAME="catyos-builder"
MODE="normal"

# Build terminal options.

case "${1:-}" in
    "")
        ;;
    --verbose)
        MODE="verbose"
        ;;
    --quiet)
        MODE="quiet"
        ;;
    --help|-h)
        cat <<'HELP'
CatyOS ISO Build System

Usage:
    ./build.sh
    ./build.sh --verbose
    ./build.sh --quiet
    ./build.sh --help

Options:
    --verbose   Show complete technical output
    --quiet     Show warnings, errors and final result
    --help      Display this help message

Default:
    Structured build progress

Detailed build logs are preserved in every mode.
HELP
        exit 0
        ;;
    *)
        echo "ERROR: Unknown option: $1" >&2
        exit 2
        ;;
esac

if [[ $# -gt 1 ]]; then
    echo "ERROR: Too many arguments." >&2
    exit 2
fi

cd "$PROJECT_ROOT"

START_TIME="$SECONDS"

# Persistent host-side diagnostic logs.

LOG_DIR="$(dirname "$PROJECT_ROOT")/.catyos-logs/iso"

mkdir -p "$LOG_DIR"

BUILD_LOG="$(mktemp "$LOG_DIR/build-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXXXX.log")"

echo "========================================"
echo "          CatyOS Build System"
echo "========================================"
echo "Architecture: x86_64"
echo "Output mode: $MODE"
echo "Log: $BUILD_LOG"

run_build() {

    set -euo pipefail

    echo "[STAGE] Host environment verification"

    source "$PROJECT_ROOT/scripts/host-preflight.sh"
    catyos_host_preflight rootful || exit 1

    echo "[STAGE] Pinned container verification"

    IMAGE_LOCK="$PROJECT_ROOT/config/container-image.lock"

    if [[ ! -r "$IMAGE_LOCK" ]]; then
        echo "ERROR: Container image lock missing." >&2
        exit 1
    fi

    EXPECTED_IMAGE="$(cat "$IMAGE_LOCK")"

    if [[ ! "$EXPECTED_IMAGE" =~ ^quay\.io/toolbx/arch-toolbox@sha256:[a-f0-9]{64}$ ]]; then
        echo "ERROR: Invalid container image lock." >&2
        exit 1
    fi

    source "$PROJECT_ROOT/scripts/container-manager.sh"

    if ! sudo podman container exists "$CONTAINER_NAME"; then
        echo "ERROR: Required builder does not exist." >&2
        echo "Run the corresponding setup.sh first." >&2
        exit 1
    fi

    catyos_verify_container_image \
        "$CONTAINER_NAME" "$EXPECTED_IMAGE" \
        sudo podman || exit 1

    # Protect the shared package repository.

    echo "[STAGE] Repository lock acquisition"



    source "$PROJECT_ROOT/scripts/repository-lock.sh" || exit 1
    catyos_acquire_repository_lock "$(dirname "$PROJECT_ROOT")" || exit 1

    # Resolve the single authoritative repository.

    echo "[STAGE] Authoritative repository selection"

    WORKSPACE="$(dirname "$PROJECT_ROOT")"

    TRANSACTION_MANAGER="$WORKSPACE/catyos-packages/scripts/repository-transaction.py"

    REPOSITORY_GENERATION="$(
        python3 "$TRANSACTION_MANAGER" resolve-current "$WORKSPACE"
    )" || exit 1

    echo "Selected repository generation: $REPOSITORY_GENERATION"

    # Standardized container lifecycle.

    echo "[STAGE] Builder container readiness"

    source "$PROJECT_ROOT/scripts/container-manager.sh"

    LIFECYCLE_IMAGE="$(cat "$PROJECT_ROOT/config/container-image.lock")"

    catyos_ensure_container_running \
        "$CONTAINER_NAME" "$LIFECYCLE_IMAGE" \
        sudo podman || exit 1

    # Enforce builder initialization readiness.

    echo "[STAGE] Builder initialization verification"

    (
        source "$PROJECT_ROOT/scripts/initialization-manager.sh" \
            || exit 1

        catyos_require_builder_ready \
            "$CONTAINER_NAME" "$PROJECT_ROOT" \
            sudo podman || exit 1

    ) || exit 1

    # Enforce approved dependency baseline.

    echo "[STAGE] Approved dependency verification"

    (
        set -euo pipefail

        source "$PROJECT_ROOT/scripts/dependency-manager.sh" \
            || exit 1

        catyos_manage_dependencies \
            --check "$CONTAINER_NAME" \
            "$PROJECT_ROOT/config/dependencies.lock" \
            sudo podman || exit 1

        echo "Approved dependency baseline verified."

    ) || exit 1

    # Isolated ISO compilation and explicit artifact identification.

    echo "[STAGE] ISO build execution"

    (
        set -euo pipefail

        ARTIFACT_LOG="$(mktemp)"

        SNAPSHOT_ROOT=""

        cleanup_build_inputs() {
            local status=$?

            rm -f -- "$ARTIFACT_LOG"

            if [[ -n "$SNAPSHOT_ROOT" ]]; then
                rm -rf -- "$SNAPSHOT_ROOT"
            fi

            return "$status"
        }

        trap cleanup_build_inputs EXIT

        echo "[STAGE] Build repository snapshot preparation"

        mkdir -p "$PROJECT_ROOT/.publish"

        SNAPSHOT_ROOT="$(
            mktemp -d "$PROJECT_ROOT/.publish/iso-repository.XXXXXXXX"
        )"

        chmod 755 "$SNAPSHOT_ROOT"

        source "$PROJECT_ROOT/scripts/repository-snapshot.sh"

        SNAPSHOT_GENERATION="$(
            catyos_create_repository_snapshot \
                "$WORKSPACE" "$SNAPSHOT_ROOT/repository"
        )" || exit 1

        test "$SNAPSHOT_GENERATION" = "$REPOSITORY_GENERATION"

        chmod 755 "$SNAPSHOT_ROOT/repository"

        # Prevent accidental writes to repository package files.
        # Directory ownership remains available for cleanup.
        find "$SNAPSHOT_ROOT/repository" \
            -maxdepth 1 -type f \
            -exec chmod a-w {} +

        echo "Repository snapshot file protection: PASS"

        CONTAINER_REPOSITORY="/workspace/.publish/${SNAPSHOT_ROOT##*/}/repository"

        echo "Repository snapshot preparation: PASS"

        # Invalidate stale custom packages in the persistent host cache.

        echo "[STAGE] Host custom package cache validation"

        source "$PROJECT_ROOT/scripts/cache-manager.sh" || exit 1

        HOST_PACKAGE_CACHE="$(
            catyos_get_cache_directory "$WORKSPACE" iso-builder
        )" || exit 1

        python3 "$PROJECT_ROOT/scripts/custom-cache-validator.py" \
            "$SNAPSHOT_ROOT/repository" \
            "$HOST_PACKAGE_CACHE" || exit 1


        sudo podman exec \
            --interactive \
            --tty \
            --workdir /workspace \
            "$CONTAINER_NAME" \
            /bin/bash /workspace/scripts/build-iso.sh \
            "$CONTAINER_REPOSITORY" "$SNAPSHOT_GENERATION" \
            2>&1 | tee "$ARTIFACT_LOG" || {
            status=$?
            echo "ERROR: ISO generation failed (exit $status)." >&2
            exit "$status"
        }

        ARTIFACT_NAME="$(
            python3 - "$ARTIFACT_LOG" <<'PYARTIFACT'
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

        echo "[STAGE] Build manifest generation"

        python3 "$PROJECT_ROOT/scripts/build-manifest.py" \
            "$(dirname "$PROJECT_ROOT")" \
            "$PROJECT_ROOT/out/$ARTIFACT_NAME" || exit 1

    ) || exit 1

    # Preserve ISO build Pacman cache.

    echo "[STAGE] Persistent package cache preservation"

    source "$PROJECT_ROOT/scripts/cache-incremental.sh" || exit 1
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
}

# Authoritative logs remain unfiltered.
# Display filtering affects only terminal presentation.

set +e

(
    set -euo pipefail
    run_build
) 2>&1 | tee "$BUILD_LOG" | awk -v mode="$MODE" '
{
    line = tolower($0)

    if (mode == "verbose") {
        print
        fflush()
        next
    }

    if (line ~ /warning|error|fatal|failed/) {
        print
        fflush()
        next
    }

    if (mode == "quiet") {
        next
    }

    if ($0 ~ /^\[STAGE\]/ ||
        $0 ~ /: PASS$/ ||
        $0 ~ /^Session:/ ||
        $0 ~ /^ISO:/ ||
        $0 ~ /^Checksum:/ ||
        $0 ~ /^=====.*=====$/) {
        print
        fflush()
    }
}'

PIPE_RESULTS=("${PIPESTATUS[@]}")

set -e

BUILD_STATUS=0

for status in "${PIPE_RESULTS[@]}"; do
    if [[ "$status" -ne 0 ]]; then
        BUILD_STATUS="$status"
        break
    fi
done

# Final execution summary.

ELAPSED=$((SECONDS - START_TIME))

WARNING_COUNT="$(grep -icE 'warning|warn:' "$BUILD_LOG" || true)"

echo
echo "========================================"
echo "             Build Summary"
echo "========================================"

if [[ "$BUILD_STATUS" -eq 0 ]]; then
    echo "Result: SUCCESS"
else
    echo "Result: FAILED"
    echo "Exit code: $BUILD_STATUS"
fi

printf 'Duration: %02dh %02dm %02ds\n' \
    "$((ELAPSED / 3600))" \
    "$((ELAPSED % 3600 / 60))" \
    "$((ELAPSED % 60))"

echo "Warning matches: $WARNING_COUNT"
echo "Detailed log: $BUILD_LOG"

if [[ "$WARNING_COUNT" -gt 0 ]]; then
    echo
    echo "Warning summary:"
    grep -iE 'warning|warn:' "$BUILD_LOG" |
        sort -u | tail -20 || true
fi

if [[ "$BUILD_STATUS" -ne 0 ]]; then
    echo
    echo "Last 25 diagnostic lines:"
    tail -25 "$BUILD_LOG"
else
    echo "Artifacts: $PROJECT_ROOT/out/"
fi

echo "========================================"

exit "$BUILD_STATUS"
