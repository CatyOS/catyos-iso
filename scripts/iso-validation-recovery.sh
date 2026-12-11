#!/usr/bin/env bash

# Explicit recovery of a completed ISO rejected during validation.
# Caller must hold repository and ISO lifecycle locks.

catyos_reopen_failed_validation() (
    set -euo pipefail

    local project="${1:?Project required}"
    local session="${2:?Session required}"
    local state artifact temporary

    source "$project/scripts/iso-session-manager.sh"
    source "$project/scripts/iso-artifact-manager.sh"
    source "$project/scripts/iso-validator.sh"

    catyos_validate_iso_session "$project" "$session"

    test ! -L "$session/.state.lock"

    exec 8>>"$session/.state.lock"
    flock -x 8

    state="$(
        catyos_read_iso_session_state "$project" "$session"
    )"

    test "$state" = FAILED

    for record in publication.pending publication.complete published-artifact
    do
        test ! -e "$session/$record"
        test ! -L "$session/$record"
    done

    test -s "$session/repository-generation"
    test ! -L "$session/repository-generation"

    artifact="$(catyos_find_session_iso "$session")"

    echo "===== RECOVERY ARTIFACT VALIDATION ====="

    catyos_validate_iso_image "$artifact" || exit 1

    temporary="$(mktemp "$session/.state.XXXXXXXX")"

    trap 'rm -f -- "$temporary"' EXIT

    printf 'VALIDATING\n' > "$temporary"

    chmod 600 "$temporary"

    mv -fT -- "$temporary" "$session/session.state"

    sync -f "$session"

    echo "ISO session recovery: FAILED -> VALIDATING"
)
