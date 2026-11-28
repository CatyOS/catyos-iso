#!/usr/bin/env bash

set -euo pipefail

CONTAINER="catyos-builder"
IMAGE="quay.io/toolbx/arch-toolbox:latest"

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

FRESH=0

if ! sudo podman container exists "$CONTAINER"; then
    echo "Creating privileged ISO builder..."

    sudo podman run -d \
        --name "$CONTAINER" \
        --privileged \
        -v "$PROJECT_ROOT:/workspace" \
        -w /workspace \
        --entrypoint /bin/bash \
        "$IMAGE" \
        -c 'exec sleep infinity'

    FRESH=1
else
    echo "Reusing existing ISO builder."
    sudo podman start "$CONTAINER" >/dev/null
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

DEPENDENCIES=(archiso gnupg grub)

if [[ "$FRESH" -eq 1 ]] ||
   ! sudo podman exec "$CONTAINER" \
        pacman -Q "${DEPENDENCIES[@]}" >/dev/null 2>&1; then

    echo "Installing required ISO dependencies..."

    sudo podman exec "$CONTAINER" \
        pacman -Syu --needed --noconfirm \
        "${DEPENDENCIES[@]}"
else
    echo "All ISO dependencies already installed."
fi

sudo podman exec "$CONTAINER" \
    git config --global --add safe.directory /workspace

mkdir -p \
    "$PROJECT_ROOT/localrepo" \
    "$PROJECT_ROOT/.publish" \
    "$(dirname "$PROJECT_ROOT")/localrepo"

test -w "$PROJECT_ROOT/localrepo"
test -w "$PROJECT_ROOT/.publish"

sudo podman exec "$CONTAINER" \
    bash -c '
        set -e
        command -v mkarchiso
        command -v repo-add
        command -v pacman-key
        command -v gpg
        test -w /workspace
    '

echo "===== ISO BUILDER READY ====="
