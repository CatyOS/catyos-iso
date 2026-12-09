#!/usr/bin/env bash

# SPDX-License-Identifier: MIT
# CatyOS container compatibility management.

catyos_verify_container_image() (
    set -euo pipefail

    local container="$1"
    local expected="$2"

    shift 2

    local -a runtime=("$@")
    local image_id
    local references

    image_id="$("${runtime[@]}" inspect "$container" \
        --format '{{.Image}}')"

    references="$("${runtime[@]}" image inspect "$image_id" \
        --format '{{range .RepoDigests}}{{println .}}{{end}}')"

    if ! grep -Fxq -- "$expected" <<< "$references"; then
        echo "ERROR: Container base image mismatch." >&2
        echo "Container: $container" >&2
        echo "Expected: $expected" >&2
        echo "Actual references: $references" >&2
        echo "Existing container preserved." >&2
        return 1
    fi

    echo "$container: Base image compatibility PASS"
)

# Start and validate an existing compatible container.
catyos_ensure_container_running() {
    local container="$1"
    local expected="$2"

    shift 2

    local -a runtime=("$@")
    local running

    if ! "${runtime[@]}" container exists "$container"; then
        echo "ERROR: Builder container does not exist: $container" >&2
        echo "Run the corresponding setup.sh first." >&2
        return 1
    fi

    catyos_verify_container_image \
        "$container" "$expected" "${runtime[@]}" || return 1

    running="$("${runtime[@]}" inspect "$container" \
        --format '{{.State.Running}}')" || return 1

    if [[ "$running" != "true" ]]; then
        echo "Starting container: $container"

        if ! 9>&- 6>&- "${runtime[@]}" start "$container" >/dev/null; then
            echo "ERROR: Container startup failed." >&2
            echo "Existing container preserved." >&2
            return 1
        fi
    else
        echo "Container already running: $container"
    fi

    if ! "${runtime[@]}" exec "$container" /bin/true; then
        echo "ERROR: Container readiness check failed." >&2
        return 1
    fi

    if ! "${runtime[@]}" exec "$container" bash -ec '
        test "$(readlink /proc/1/exe)" = /run/podman-init
    '; then
        echo "ERROR: Dedicated container init is missing." >&2
        return 1
    fi

    echo "$container: Process reaper verification PASS"

    echo "$container: Runtime readiness PASS"
}
