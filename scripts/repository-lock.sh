#!/usr/bin/env bash

# SPDX-License-Identifier: MIT
# CatyOS workspace repository operation locking.
#
# During migration, acquire the legacy lock first,
# followed by the centralized repository lock.
#
# Call from the operation's parent shell.
# File descriptors 9 and 6 must remain open for
# the complete operation lifecycle.

catyos_acquire_repository_lock() {

    local workspace="${1:?Workspace required}"
    local management="$workspace/.catyos-repository"
    local legacy="$workspace/localrepo"
    local timeout="${CATYOS_LOCK_TIMEOUT:-120}"

    if [[ ! "$timeout" =~ ^[1-9][0-9]*$ ]]; then
        echo "ERROR: Invalid repository lock timeout." >&2
        return 1
    fi

    if [[ -L "$management" || -L "$legacy" ]]; then
        echo "ERROR: Invalid repository workspace path." >&2
        return 1
    fi

    mkdir -p -- "$management" "$legacy" || return 1

    if [[ -L "$legacy/.build.lock" ||
          -L "$management/repository.lock" ]]; then

        echo "ERROR: Repository lock cannot be a symbolic link." >&2
        return 1

    fi

    for lock in \
        "$legacy/.build.lock" \
        "$management/repository.lock"
    do
        if [[ -e "$lock" && ! -f "$lock" ]]; then
            echo "ERROR: Invalid lock file: $lock" >&2
            return 1
        fi
    done

    exec 9>>"$legacy/.build.lock" || return 1

    if ! flock -x -w "$timeout" 9; then

        echo "ERROR: Legacy repository lock is busy." >&2
        exec 9>&-
        return 1

    fi

    if ! { exec 6>>"$management/repository.lock"; }; then
        exec 9>&-
        return 1
    fi

    if ! flock -x -w "$timeout" 6; then

        echo "ERROR: Central repository lock is busy." >&2

        exec 6>&-
        exec 9>&-

        return 1

    fi

    echo "Centralized repository lock: PASS"

}

catyos_release_repository_lock() {

    exec 6>&-
    exec 9>&-

}
