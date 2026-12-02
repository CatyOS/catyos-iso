#!/usr/bin/env bash

# CatyOS isolated ISO build session management.

catyos_create_iso_session() (
    set -euo pipefail

    local project="${1:?Project root required}"
    local root="$project/build/sessions"
    local timestamp session directory

    umask 077

    test -d "$project" || exit 1

    for directory in "$project/build" "$root"
    do

        if [[ -L "$directory" ]]; then
            echo "ERROR: Unexpected symbolic link: $directory" >&2
            exit 1
        fi

        mkdir -p -- "$directory" || exit 1

        test -d "$directory" || exit 1
        test -w "$directory" || exit 1

    done

    timestamp="$(date -u +%Y%m%dT%H%M%SZ)" || exit 1

    session="$(mktemp -d "$root/$timestamp-XXXXXXXX")" \
        || exit 1

    mkdir -- "$session/output" || exit 1

    printf 'CREATED\n' > "$session/session.state" \
        || exit 1

    printf '%s\n' "$session"
)

catyos_validate_iso_session() (
    set -euo pipefail

    local project="${1:?Project root required}"
    local session="${2:?Session required}"
    local root="$project/build/sessions"
    local name directory

    for directory in "$project/build" "$root" "$session"
    do

        test -d "$directory" || exit 1
        test ! -L "$directory" || exit 1

    done

    name="${session##*/}"

    if [[ ! "$name" =~ ^[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}$ ]]; then

        echo "ERROR: Invalid session identifier." >&2
        exit 1

    fi

    if [[ "$(dirname "$session")" != "$root" ]]; then

        echo "ERROR: Session outside approved directory." >&2
        exit 1

    fi

    test -d "$session/output" || exit 1
    test ! -L "$session/output" || exit 1

    test -f "$session/session.state" || exit 1
    test ! -L "$session/session.state" || exit 1

    echo "ISO session validation: PASS"
)


# Guarded ISO lifecycle state management.

catyos_read_iso_session_state() (
    set -euo pipefail

    local project="${1:?Project required}"
    local session="${2:?Session required}"
    local state

    catyos_validate_iso_session "$project" "$session" \
        >&2 || exit 1

    state="$(cat "$session/session.state")" || exit 1

    case "$state" in

        CREATED|PREPARING|BUILDING|VALIDATING|COMPLETED|FAILED|INTERRUPTED)
            printf '%s\n' "$state"
            ;;

        *)
            echo "ERROR: Invalid session state: $state" >&2
            exit 1
            ;;

    esac
)

catyos_transition_iso_session() (
    set -euo pipefail

    local project="${1:?Project required}"
    local session="${2:?Session required}"
    local requested="${3:?Requested state required}"
    local current temporary

    catyos_validate_iso_session "$project" "$session" \
        >/dev/null || exit 1

    test ! -L "$session/.state.lock" || exit 1

    exec 8>>"$session/.state.lock" || exit 1

    flock -x 8 || exit 1

    current="$(
        catyos_read_iso_session_state "$project" "$session"
    )" || exit 1

    case "$current:$requested" in

        CREATED:PREPARING|\
        PREPARING:BUILDING|\
        BUILDING:VALIDATING|\
        VALIDATING:COMPLETED|\
        CREATED:FAILED|\
        PREPARING:FAILED|\
        BUILDING:FAILED|\
        VALIDATING:FAILED|\
        CREATED:INTERRUPTED|\
        PREPARING:INTERRUPTED|\
        BUILDING:INTERRUPTED|\
        VALIDATING:INTERRUPTED)

            ;;

        *)

            echo "ERROR: Invalid lifecycle transition:" >&2
            echo "$current -> $requested" >&2
            exit 1

            ;;

    esac

    temporary="$(mktemp "$session/.state.XXXXXX")" \
        || exit 1

    trap 'rm -f -- "$temporary"' EXIT

    printf '%s\n' "$requested" > "$temporary" \
        || exit 1

    chmod 600 "$temporary" || exit 1

    mv -fT -- "$temporary" "$session/session.state" \
        || exit 1

    echo "ISO session: $current -> $requested"

)


# ISO session inventory and stale-state reporting.

catyos_report_iso_sessions() (
    set -euo pipefail

    local project="${1:?Project required}"
    local root="$project/build/sessions"
    local session state classification

    local total=0
    local completed=0
    local unfinished=0
    local failed=0
    local invalid=0

    if [[ ! -e "$root" && ! -L "$root" ]]; then

        echo "No ISO build sessions available."

        exit 0

    fi

    test ! -L "$project/build" || exit 1
    test ! -L "$root" || exit 1
    test -d "$root" || exit 1

    shopt -s nullglob

    echo "===== ISO SESSION INVENTORY ====="

    for session in "$root"/*
    do

        total=$((total + 1))

        if ! state="$(
            catyos_read_iso_session_state \
                "$project" "$session" 2>/dev/null
        )"
        then

            echo "${session##*/} | INVALID"

            invalid=$((invalid + 1))

            continue

        fi

        case "$state" in

            COMPLETED)

                classification="Completed"
                completed=$((completed + 1))

                ;;

            FAILED|INTERRUPTED)

                classification="Terminal unsuccessful"
                failed=$((failed + 1))

                ;;

            CREATED|PREPARING|BUILDING|VALIDATING)

                classification="Unfinished - activity check required"
                unfinished=$((unfinished + 1))

                ;;

        esac

        printf '%s | %s | %s\n' \
            "${session##*/}" \
            "$state" \
            "$classification"

    done

    echo "===== SESSION SUMMARY ====="

    echo "Total sessions: $total"
    echo "Completed sessions: $completed"
    echo "Unfinished sessions: $unfinished"
    echo "Unsuccessful sessions: $failed"
    echo "Invalid sessions: $invalid"

    test "$invalid" -eq 0 || exit 1

)


# Guarded interrupted-session recovery.
#
# Caller must hold the shared host workspace lock and
# the exclusive container-side ISO lifecycle lock.
#
# Recovery preserves session contents.

catyos_recover_interrupted_sessions() (
    set -euo pipefail

    local project="${1:?Project required}"
    local authorization="${2:?Authorization required}"

    local root="$project/build/sessions"
    local session state

    local recovered=0
    local preserved=0

    if [[ "$authorization" != "--exclusive-lifecycle-lock" ]]; then

        echo "ERROR: Recovery authorization missing." >&2

        exit 1

    fi

    if [[ ! -e "$root" && ! -L "$root" ]]; then

        echo "No previous ISO sessions require recovery."

        exit 0

    fi

    test ! -L "$project/build" || exit 1
    test ! -L "$root" || exit 1
    test -d "$root" || exit 1

    shopt -s nullglob

    # Validate all session records before changing any.

    for session in "$root"/*
    do

        catyos_read_iso_session_state \
            "$project" "$session" \
            >/dev/null || exit 1

    done

    for session in "$root"/*
    do

        state="$(
            catyos_read_iso_session_state \
                "$project" "$session"
        )" || exit 1

        case "$state" in

            CREATED|PREPARING|BUILDING|VALIDATING)

                catyos_transition_iso_session \
                    "$project" \
                    "$session" \
                    INTERRUPTED || exit 1

                recovered=$((recovered + 1))

                ;;

            COMPLETED|FAILED|INTERRUPTED)

                preserved=$((preserved + 1))

                ;;

        esac

    done

    echo "Interrupted sessions classified: $recovered"
    echo "Terminal sessions preserved: $preserved"

    echo "Session recovery: PASS"

)


# Exclusive container-side ISO lifecycle lock.

catyos_acquire_iso_lifecycle_lock() {

    local lock="/run/lock/catyos-iso-lifecycle.lock"

    test "$EUID" -eq 0 || return 1

    test ! -L "$lock" || return 1

    if [[ -e "$lock" && ! -f "$lock" ]]; then

        echo "ERROR: Invalid lifecycle lock file." >&2

        return 1

    fi

    exec 7>>"$lock" || return 1

    if ! flock -n -x 7; then

        echo "ERROR: Another ISO lifecycle operation is active." >&2

        exec 7>&-

        return 1

    fi

    echo "Exclusive ISO lifecycle lock acquired."

}
