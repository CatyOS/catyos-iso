#!/usr/bin/env bash

set -euo pipefail

# CatyOS isolated ISO build lifecycle.

if [[ $EUID -ne 0 ]]; then
    echo "ERROR: ISO building requires root privileges."
    exit 1
fi

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$PROJECT_ROOT"

echo "[STAGE] ISO build environment verification"

for command in mkarchiso xorriso sha256sum python3 flock
do
    command -v "$command" >/dev/null || exit 1
done

source "$PROJECT_ROOT/scripts/iso-session-manager.sh"
source "$PROJECT_ROOT/scripts/iso-artifact-manager.sh"
source "$PROJECT_ROOT/scripts/iso-validator.sh"

test -s "$PROJECT_ROOT/localrepo/catyos.db"

catyos_acquire_iso_lifecycle_lock || exit 1

# Reject unmanaged concurrent ArchISO processes.

for process in /proc/[0-9]*/cmdline
do
    [[ -r "$process" ]] || continue

    arguments="$(tr '\0' '\n' < "$process" 2>/dev/null)" \
        || continue

    if grep -Eq '(^|/)mkarchiso$' <<< "$arguments"; then

        echo "ERROR: Existing ArchISO process detected." >&2
        exit 1

    fi
done

# Recover unfinished artifact publications.

echo "[STAGE] Previous build session verification"

(
    shopt -s nullglob

    for previous in "$PROJECT_ROOT/build/sessions/"*
    do

        if [[ -e "$previous/publication.pending" ||
              -L "$previous/publication.pending" ]]
        then

            catyos_recover_iso_publication \
                "$PROJECT_ROOT" "$previous" || exit 1

        elif [[ -e "$previous/publication.complete" ||
                -L "$previous/publication.complete" ]]
        then

            previous_state="$(
                catyos_read_iso_session_state \
                    "$PROJECT_ROOT" "$previous"
            )" || exit 1

            if [[ "$previous_state" != COMPLETED ]]; then

                catyos_recover_iso_publication \
                    "$PROJECT_ROOT" "$previous" || exit 1

            fi

        fi

    done

) || exit 1

catyos_recover_interrupted_sessions \
    "$PROJECT_ROOT" \
    --exclusive-lifecycle-lock || exit 1

echo "[STAGE] Build session initialization"

SESSION="$(
    catyos_create_iso_session "$PROJECT_ROOT"
)" || exit 1

echo "Session: ${SESSION##*/}"
echo "Directory: $SESSION"

FINAL_STATE="FAILED"

finalize_session() {

    local status=$?

    trap - EXIT INT TERM HUP

    local current

    current="$(
        catyos_read_iso_session_state \
            "$PROJECT_ROOT" "$SESSION"
    )" || exit "$status"

    # Successful publication requires no recovery warning.

    if [[ "$status" -eq 0 &&
          "$current" == COMPLETED ]]; then
        exit 0
    fi

    if [[ -e "$SESSION/publication.pending" ||
          -e "$SESSION/publication.complete" ]]
    then

        echo "WARNING: Publication state retained for recovery." >&2

        exit "$status"

    fi

    case "$current" in

        CREATED|PREPARING|BUILDING|VALIDATING)

            catyos_transition_iso_session \
                "$PROJECT_ROOT" \
                "$SESSION" \
                "$FINAL_STATE" || true

            ;;

    esac

    if [[ "$status" -ne 0 ]]; then
        echo "ERROR: ISO session failed or interrupted." >&2
        echo "Diagnostic directory: $SESSION" >&2
    fi

    exit "$status"
}

trap finalize_session EXIT

trap 'FINAL_STATE=INTERRUPTED; exit 130' INT
trap 'FINAL_STATE=INTERRUPTED; exit 143' TERM
trap 'FINAL_STATE=INTERRUPTED; exit 129' HUP

echo "[STAGE] Build profile preparation"

catyos_transition_iso_session \
    "$PROJECT_ROOT" "$SESSION" PREPARING

bash "$PROJECT_ROOT/scripts/prepare-config.sh" "$SESSION"

test -s "$SESSION/pacman.conf"

test ! -e "$SESSION/work"
test ! -L "$SESSION/work"

catyos_transition_iso_session \
    "$PROJECT_ROOT" "$SESSION" BUILDING

echo "[STAGE] ArchISO image generation"

# Preserve complete native ArchISO output.

mkarchiso -v \
    -C "$SESSION/pacman.conf" \
    -w "$SESSION/work" \
    -o "$SESSION/output" \
    "$PROJECT_ROOT/profile" \
    2>&1 | tee "$SESSION/build.log"

echo "[STAGE] ISO artifact validation"

catyos_transition_iso_session \
    "$PROJECT_ROOT" "$SESSION" VALIDATING

ARTIFACT="$(
    catyos_find_session_iso "$SESSION"
)" || exit 1

# Transactional ISO artifact publication.

echo "[STAGE] Validated artifact publication"

PUBLISHED="$(
    catyos_publish_validated_iso \
        "$PROJECT_ROOT" "$SESSION"
)" || exit 1

printf '%s\n' "${PUBLISHED##*/}" \
    > "$SESSION/published-artifact"

catyos_transition_iso_session \
    "$PROJECT_ROOT" "$SESSION" COMPLETED

echo "===== CATYOS ISO BUILD COMPLETED ====="

echo "Session: ${SESSION##*/}"
echo "ISO: $PUBLISHED"
echo "Checksum: $PUBLISHED.sha256"

ls -lh "$PUBLISHED" "$PUBLISHED.sha256"

# Explicit ISO artifact identification.

printf "CATYOS_BUILD_ARTIFACT=%s\n" "${PUBLISHED##*/}"
