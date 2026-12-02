#!/usr/bin/env bash

catyos_generate_snapshot_mirrorlist() {
    local lock="$1"
    local snapshot
    local normalized

    if [[ ! -s "$lock" ]]; then
        echo "ERROR: Snapshot configuration missing." >&2
        return 1
    fi

    snapshot="$(cat "$lock")" || return 1

    if [[ ! "$snapshot" =~ ^[0-9]{4}/[0-9]{2}/[0-9]{2}$ ]]; then
        echo "ERROR: Invalid snapshot date format." >&2
        return 1
    fi

    normalized="$(date -u -d "${snapshot//\//-}" +%Y/%m/%d)" \
        || return 1

    if [[ "$normalized" != "$snapshot" ]]; then
        echo "ERROR: Invalid snapshot date." >&2
        return 1
    fi

    printf 'Server = https://archive.archlinux.org/repos/%s/$repo/os/$arch\n' \
        "$snapshot"
}

catyos_generate_snapshot_pacman_config() (
    set -euo pipefail

    local lock="${1:?Snapshot lock required}"
    local mirror

    mirror="$(catyos_generate_snapshot_mirrorlist "$lock")" \
        || exit 1

    printf '%s\n' \
        '[options]' \
        'Architecture = auto' \
        'SigLevel = Required DatabaseOptional' \
        'LocalFileSigLevel = Required' \
        '' \
        '[core]' \
        "$mirror" \
        '' \
        '[extra]' \
        "$mirror"
)
