#!/usr/bin/env bash

# CatyOS ISO artifact naming and publication.

catyos_resolve_iso_artifact_name() (
    set -euo pipefail

    local session="${1:?Session required}"
    local artifact="${2:?Artifact required}"

    local session_id="${session##*/}"
    local filename="${artifact##*/}"

    if [[ ! "$session_id" =~ ^[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}$ ]]; then

        echo "ERROR: Invalid session identifier." >&2

        exit 1

    fi

    if [[ ! "$filename" =~ ^catyos-[0-9]{4}\.[0-9]{2}\.[0-9]{2}-x86_64\.iso$ ]]; then

        echo "ERROR: Unexpected ISO filename: $filename" >&2

        exit 1

    fi

    printf '%s-%s.iso\n' \
        "${filename%.iso}" \
        "$session_id"

)

catyos_find_session_iso() (
    set -euo pipefail

    local session="${1:?Session required}"

    local output="$session/output"

    local -a artifacts

    test -d "$output" || exit 1

    test ! -L "$output" || exit 1

    shopt -s nullglob

    artifacts=("$output"/*.iso)

    if [[ "${#artifacts[@]}" -ne 1 ]]; then

        echo "ERROR: Expected exactly one ISO artifact." >&2

        exit 1

    fi

    test -f "${artifacts[0]}" || exit 1

    test ! -L "${artifacts[0]}" || exit 1

    test -s "${artifacts[0]}" || exit 1

    printf '%s\n' "${artifacts[0]}"

)

catyos_publish_iso_artifact() (
    set -euo pipefail

    local project="${1:?Project required}"
    local session="${2:?Session required}"

    local artifact filename destination state

    source "$project/scripts/iso-session-manager.sh" \
        || exit 1

    catyos_validate_iso_session \
        "$project" "$session" >&2 || exit 1

    state="$(
        catyos_read_iso_session_state "$project" "$session"
    )" || exit 1

    if [[ "$state" != "VALIDATING" ]]; then

        echo "ERROR: Invalid publication state." >&2

        exit 1

    fi

    artifact="$(
        catyos_find_session_iso "$session"
    )" || exit 1

    filename="$(
        catyos_resolve_iso_artifact_name \
            "$session" "$artifact"
    )" || exit 1

    test ! -L "$project/out" || exit 1

    mkdir -p -- "$project/out" || exit 1

    destination="$project/out/$filename"

    if [[ -e "$destination" || -L "$destination" ]]; then

        echo "ERROR: ISO destination already exists." >&2

        exit 1

    fi

    # Atomic no-overwrite publication on the same filesystem.
    # Preserve the session artifact for diagnostics.

    ln -T -- "$artifact" "$destination" || exit 1

    printf '%s\n' "$destination"

)


# ISO artifact checksum generation.

catyos_generate_iso_checksum() (
    set -euo pipefail

    local artifact="${1:?ISO artifact required}"

    local directory filename temporary destination

    test -f "$artifact" || exit 1
    test ! -L "$artifact" || exit 1
    test -s "$artifact" || exit 1

    directory="$(dirname "$artifact")" || exit 1

    filename="${artifact##*/}"

    destination="$artifact.sha256"

    test ! -e "$destination" || exit 1
    test ! -L "$destination" || exit 1

    temporary="$(mktemp "$directory/.checksum.XXXXXX")" \
        || exit 1

    trap 'rm -f -- "$temporary"' EXIT

    (
        cd "$directory" || exit 1

        sha256sum -- "$filename"

    ) > "$temporary" || exit 1

    (
        cd "$directory" || exit 1

        sha256sum --check "$temporary"

    ) || exit 1

    chmod 644 "$temporary" || exit 1

    ln -T -- "$temporary" "$destination" || exit 1

    echo "ISO checksum generated: $destination"

)


# Transactional ISO artifact publication.

catyos_publish_validated_iso() (
    set -euo pipefail

    local project="${1:?Project required}"
    local session="${2:?Session required}"

    local artifact filename destination
    local state checksum journal temporary

    source "$project/scripts/iso-session-manager.sh" \
        || exit 1

    source "$project/scripts/iso-validator.sh" \
        || exit 1

    state="$(
        catyos_read_iso_session_state "$project" "$session"
    )" || exit 1

    test "$state" = VALIDATING || exit 1

    artifact="$(
        catyos_find_session_iso "$session"
    )" || exit 1

    catyos_validate_iso_image "$artifact" >&2 || exit 1

    filename="$(
        catyos_resolve_iso_artifact_name \
            "$session" "$artifact"
    )" || exit 1

    test ! -L "$project/out" || exit 1

    mkdir -p -- "$project/out" || exit 1

    destination="$project/out/$filename"

    journal="$session/publication.pending"

    for target in \
        "$destination" \
        "$destination.sha256" \
        "$journal" \
        "$session/publication.complete"
    do
        test ! -e "$target" || exit 1
        test ! -L "$target" || exit 1
    done

    temporary="$(mktemp -d "$session/.publish.XXXXXX")" \
        || exit 1

    trap 'rm -rf -- "$temporary"' EXIT

    checksum="$(sha256sum -- "$artifact")" || exit 1

    checksum="${checksum%% *}"

    [[ "$checksum" =~ ^[a-f0-9]{64}$ ]] || exit 1

    printf '%s  %s\n' "$checksum" "$filename" \
        > "$temporary/checksum" || exit 1

    printf '%s\n%s\n' "$filename" "$checksum" \
        > "$temporary/journal" || exit 1

    chmod 444 "$artifact" || exit 1
    chmod 644 "$temporary/checksum" || exit 1

    # Record intended publication before exposing artifacts.

    ln -T -- "$temporary/journal" "$journal" || exit 1

    sync -f "$session" || exit 1

    # Never overwrite existing output files.

    ln -T -- "$artifact" "$destination" || exit 1

    ln -T -- "$temporary/checksum" \
        "$destination.sha256" || exit 1

    (
        cd "$project/out" || exit 1

        sha256sum -c -- "$filename.sha256" >&2

    ) || exit 1

    sync -f "$project/out" || exit 1

    mv -T -- "$journal" \
        "$session/publication.complete" || exit 1

    sync -f "$session" || exit 1

    printf '%s\n' "$destination"

)


# ISO publication recovery verification.

catyos_recover_iso_publication() (
    set -euo pipefail

    local project="${1:?Project required}"
    local session="${2:?Session required}"

    local pending="$session/publication.pending"
    local complete="$session/publication.complete"

    local record filename checksum destination
    local artifact expected state actual

    local -a fields

    catyos_validate_iso_session \
        "$project" "$session" >/dev/null || exit 1

    test ! -L "$pending" || exit 1
    test ! -L "$complete" || exit 1

    if [[ -e "$pending" && -e "$complete" ]]; then
        echo "ERROR: Conflicting publication records." >&2
        exit 1
    fi

    if [[ -e "$pending" ]]; then
        record="$pending"
    elif [[ -e "$complete" ]]; then
        record="$complete"
    else
        exit 0
    fi

    test -f "$record" || exit 1

    mapfile -t fields < "$record" || exit 1

    test "${#fields[@]}" -eq 2 || exit 1

    filename="${fields[0]}"
    checksum="${fields[1]}"

    [[ "$checksum" =~ ^[a-f0-9]{64}$ ]] || exit 1

    artifact="$(
        catyos_find_session_iso "$session"
    )" || exit 1

    expected="$(
        catyos_resolve_iso_artifact_name \
            "$session" "$artifact"
    )" || exit 1

    test "$filename" = "$expected" || exit 1

    test ! -L "$project/out" || exit 1

    destination="$project/out/$filename"

    test ! -L "$destination" || exit 1
    test ! -L "$destination.sha256" || exit 1

    state="$(
        catyos_read_iso_session_state \
            "$project" "$session"
    )" || exit 1

    if [[ ! -e "$destination" &&
          ! -e "$destination.sha256" &&
          "$record" = "$pending" ]]
    then
        echo "Unpublished session preserved: ${session##*/}"
        exit 0
    fi

    if [[ ! -f "$destination" ||
          ! -f "$destination.sha256" ]]
    then
        echo "ERROR: Incomplete ISO publication." >&2
        echo "Session: $session" >&2
        echo "Expected artifact: $destination" >&2
        exit 1
    fi

    cmp -s "$destination.sha256" \
        <(printf '%s  %s\n' "$checksum" "$filename") \
        || exit 1

    actual="$(sha256sum -- "$destination")" || exit 1

    test "${actual%% *}" = "$checksum" || exit 1

    case "$state" in
        VALIDATING|COMPLETED)
            ;;
        *)
            echo "ERROR: Publication state requires manual review." >&2
            exit 1
            ;;
    esac

    if [[ "$record" = "$pending" ]]; then

        mv -T -- "$pending" "$complete" || exit 1

        sync -f "$session" || exit 1

    fi

    if [[ "$state" = VALIDATING ]]; then

        catyos_transition_iso_session \
            "$project" "$session" COMPLETED || exit 1

    fi

    echo "Publication recovery: PASS (${session##*/})"

)
