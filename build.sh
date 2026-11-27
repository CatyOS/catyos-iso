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

SHARED_REPO="$(dirname "$PROJECT_ROOT")/localrepo"

test -d "$SHARED_REPO"

exec 9>"$SHARED_REPO/.build.lock"
flock -x 9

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

sudo podman start "$CONTAINER_NAME" >/dev/null

sudo podman exec -it \
    --workdir /workspace \
    "$CONTAINER_NAME" \
    /bin/bash /workspace/scripts/build-iso.sh

echo "Build artifacts available in:"
echo "$PROJECT_ROOT/out/"
