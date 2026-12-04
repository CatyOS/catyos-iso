#!/usr/bin/env bash

set -euo pipefail

# Standardized host preflight.
PREFLIGHT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$PREFLIGHT_ROOT/scripts/host-preflight.sh"
catyos_host_preflight rootful || exit 1


CONTAINER="catyos-builder"
# Load the version-controlled container image.
IMAGE_LOCK="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/config/container-image.lock"

if [[ ! -r "$IMAGE_LOCK" ]]; then
    echo "ERROR: Container image lock not found." >&2
    exit 1
fi

IMAGE="$(cat "$IMAGE_LOCK")"

if [[ ! "$IMAGE" =~ ^quay\.io/toolbx/arch-toolbox@sha256:[a-f0-9]{64}$ ]]; then
    echo "ERROR: Invalid container image reference." >&2
    exit 1
fi

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ $EUID -eq 0 ]]; then
    echo "ERROR: Run as a normal user, not root."
    exit 1
fi

for cmd in podman git flock sudo; do
    if ! command -v "$cmd" >/dev/null; then
        echo "ERROR: Missing host dependency: $cmd"
        echo "Fedora: sudo dnf install podman git util-linux"
        echo "Kubuntu: sudo apt install podman git util-linux"
        exit 1
    fi
done

sudo -v

# Standardized initialization lifecycle.
source "$PROJECT_ROOT/scripts/initialization-manager.sh"
source "$PROJECT_ROOT/scripts/reconstruction-manager.sh"

SHARED_REPO="$(dirname "$PROJECT_ROOT")/localrepo"

mkdir -p "$SHARED_REPO"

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

# Initialize standardized cache workspace.

source "$PROJECT_ROOT/scripts/cache-manager.sh" || exit 1

catyos_initialize_cache_workspace \
    "$(dirname "$PROJECT_ROOT")" || exit 1


FRESH=0
BUILDER_ID=""

# Enforce existing container compatibility.
source "$(dirname "$IMAGE_LOCK")/../scripts/container-manager.sh"

if sudo podman container exists "$CONTAINER"; then
    catyos_verify_container_image "$CONTAINER" "$IMAGE" sudo podman || exit 1
fi

if ! sudo podman container exists "$CONTAINER"; then

    echo "Creating privileged ISO builder..."

    BUILDER_ID="$(9>&- sudo podman run -d \
        --name "$CONTAINER" \
        --privileged \
        -v "$PROJECT_ROOT:/workspace" \
        -w /workspace \
        --entrypoint /bin/bash \
        "$IMAGE" \
        -c 'exec sleep infinity')"

    FRESH=1

    catyos_verify_container_identity \
        "$CONTAINER" "$BUILDER_ID" sudo podman || exit 1
else
    echo "Reusing existing ISO builder."
    # Standardized container lifecycle.
    LIFECYCLE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    source "$LIFECYCLE_ROOT/scripts/container-manager.sh"
    LIFECYCLE_IMAGE="$(cat "$LIFECYCLE_ROOT/config/container-image.lock")"
    catyos_ensure_container_running \
        "$CONTAINER" "$LIFECYCLE_IMAGE" sudo podman || exit 1
fi

PRIVILEGED="$(sudo podman inspect "$CONTAINER" \
    --format '{{.HostConfig.Privileged}}')"

if [[ "$PRIVILEGED" != "true" ]]; then
    echo "ERROR: Existing ISO builder is not privileged."
    exit 1
fi

MOUNT_SOURCE="$(sudo podman inspect "$CONTAINER" \
    --format '{{range .Mounts}}{{if eq .Destination "/workspace"}}{{.Source}}{{end}}{{end}}')"

if [[ "$MOUNT_SOURCE" != "$PROJECT_ROOT" ]]; then
    echo "ERROR: Existing container uses a different workspace."
    echo "Expected: $PROJECT_ROOT"
    echo "Actual: $MOUNT_SOURCE"
    exit 1
fi



# Recover interrupted builder initialization.

RESUME=0

ENVIRONMENT_FP="$(catyos_generate_environment_fingerprint \
    "$PROJECT_ROOT")" || exit 1

if [[ "$FRESH" -eq 0 ]]; then

    BUILDER_ID="$(catyos_get_container_identity \
        "$CONTAINER" sudo podman)" || exit 1

    INITIALIZATION_STATE="$(
        catyos_classify_builder_initialization \
            "$BUILDER_ID" "$ENVIRONMENT_FP" sudo podman
    )" || exit 1

    case "$INITIALIZATION_STATE" in

        ready)
            echo "Existing initialization state: ready"
            ;;

        incomplete)
            echo "Interrupted builder initialization detected."

            # Reject recovery when other container processes are active.

            PROCESS_LIST="$(
                sudo podman top "$BUILDER_ID" pid
            )" || exit 1

            if ! awk '
                NR > 1 && $1 != "1" { busy = 1 }
                END { exit (NR < 2 || busy) }
            ' <<< "$PROCESS_LIST"
            then
                echo "ERROR: Builder is not idle." >&2
                echo "$PROCESS_LIST" >&2
                exit 1
            fi

            sudo podman exec --user 0 "$BUILDER_ID" \
                bash -ec 'test ! -e /var/lib/pacman/db.lck' \
                || exit 1

            RESUME=1
            FRESH=1

            echo "Resuming validated incomplete initialization."
            ;;

        *)
            echo "ERROR: Unexpected initialization state." >&2
            exit 1
            ;;

    esac

fi

if [[ "$FRESH" -eq 1 ]]; then

    if [[ "$RESUME" -eq 0 ]]; then

        catyos_write_initialization_state \
            "$CONTAINER" "$BUILDER_ID" "$ENVIRONMENT_FP" \
            incomplete sudo podman || exit 1

    fi

# Configure approved repository snapshot.
(
    set -euo pipefail

    source "$PROJECT_ROOT/scripts/snapshot-manager.sh"

    SNAPSHOT_CONFIG="$(mktemp)"
    trap 'rm -f -- "$SNAPSHOT_CONFIG"' EXIT

    catyos_generate_snapshot_pacman_config \
        "$PROJECT_ROOT/config/repository-snapshot.lock" \
        > "$SNAPSHOT_CONFIG" || exit 1

    test -s "$SNAPSHOT_CONFIG" || exit 1

    sudo podman exec -i --user 0 "$BUILDER_ID" bash -ec '
        umask 022
        temporary="$(mktemp /etc/.catyos-pacman.XXXXXX)"
        trap '\''rm -f -- "$temporary"'\'' EXIT
        cat > "$temporary"
        test -s "$temporary"
        chmod 644 "$temporary"
        mv -f "$temporary" /etc/catyos-pacman.conf
    ' < "$SNAPSHOT_CONFIG" || exit 1

    echo "Approved snapshot configuration installed."
) || exit 1


    # Restore persistent Pacman cache.

    if ! catyos_import_pacman_cache \
        "$BUILDER_ID" \
        "$(dirname "$PROJECT_ROOT")" \
        iso-builder \
        sudo podman
    then
        echo "WARNING: Cache restoration failed." >&2
        echo "Continuing with normal dependency reconstruction." >&2
    fi

    catyos_reconstruct_dependencies \
        --fresh-initialization \
        "$BUILDER_ID" "$PROJECT_ROOT" \
        sudo podman || exit 1

else

    BUILDER_ID="$(catyos_get_container_identity \
        "$CONTAINER" sudo podman)"

    catyos_require_builder_ready \
        "$BUILDER_ID" "$PROJECT_ROOT" \
        sudo podman || exit 1

fi

sudo podman exec "$BUILDER_ID" \
    git config --global --add safe.directory /workspace

mkdir -p \
    "$PROJECT_ROOT/localrepo" \
    "$PROJECT_ROOT/.publish" \
    "$(dirname "$PROJECT_ROOT")/localrepo"

test -w "$PROJECT_ROOT/localrepo"
test -w "$PROJECT_ROOT/.publish"

sudo podman exec "$BUILDER_ID" \
    bash -c '
        set -e
        command -v mkarchiso
        command -v repo-add
        command -v pacman-key
        command -v gpg
        test -w /workspace
    '

# Final initialization validation.

catyos_verify_container_identity \
    "$CONTAINER" "$BUILDER_ID" sudo podman || exit 1

if [[ "$FRESH" -eq 1 ]]; then

    catyos_verify_builder_environment \
        "$BUILDER_ID" "$PROJECT_ROOT" \
        sudo podman || exit 1

    test "$ENVIRONMENT_FP" = \
        "$(catyos_generate_environment_fingerprint "$PROJECT_ROOT")"

    catyos_write_initialization_state \
        "$CONTAINER" "$BUILDER_ID" "$ENVIRONMENT_FP" \
        ready sudo podman || exit 1

fi

catyos_require_builder_ready \
    "$CONTAINER" "$PROJECT_ROOT" \
    sudo podman || exit 1

# Preserve fresh builder Pacman cache.

source "$PROJECT_ROOT/scripts/cache-incremental.sh" || exit 1

if [[ "$FRESH" -eq 1 ]]; then

    if ! catyos_export_pacman_cache_incremental \
        "$BUILDER_ID" \
        "$(dirname "$PROJECT_ROOT")" \
        iso-builder \
        sudo podman
    then
        echo "WARNING: Persistent cache export failed." >&2
        echo "Builder readiness is unaffected." >&2
    fi

fi

echo "===== ISO BUILDER READY ====="
