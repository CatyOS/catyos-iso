#!/usr/bin/env bash

set -euo pipefail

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

source "$PROJECT_ROOT/scripts/package-registry.sh"
load_registry
collect_packages

sudo podman start "$CONTAINER_NAME" >/dev/null

sudo podman exec -it \
    --workdir /workspace \
    "$CONTAINER_NAME" \
    /bin/bash /workspace/scripts/build-iso.sh

echo "Build artifacts available in:"
echo "$PROJECT_ROOT/out/"
