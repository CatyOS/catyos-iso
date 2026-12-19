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

if [[ $# -ne 2 ]]; then
    echo "ERROR: Repository snapshot and generation required." >&2
    exit 1
fi

REPO_DIR="$1"
REPOSITORY_GENERATION="$2"

if [[ ! "$REPOSITORY_GENERATION" =~ ^sha256-[a-f0-9]{64}$ ]]; then
    echo "ERROR: Invalid repository generation identifier." >&2
    exit 1
fi

if [[ ! "$REPO_DIR" =~ ^/workspace/\.publish/iso-repository\.[A-Za-z0-9]+/repository$ ]]; then
    echo "ERROR: Invalid repository snapshot path." >&2
    exit 1
fi

test -d "$REPO_DIR"
test ! -L "$REPO_DIR"
test -s "$REPO_DIR/catyos.db"


# Verify the snapshot against its authoritative generation ID.

verify_repository_snapshot() {
    python3 - "$REPO_DIR" "$REPOSITORY_GENERATION" <<'PYCHECK'
import hashlib
import json
import os
import sys
from pathlib import Path

repository = Path(sys.argv[1])
expected = sys.argv[2]

inventory = {}

for entry in sorted(repository.iterdir()):

    if entry.is_symlink():

        target = os.readlink(entry)

        if (
            entry.name not in ("catyos.db", "catyos.files")
            or target != entry.name + ".tar.gz"
            or not (repository / target).is_file()
            or (repository / target).is_symlink()
        ):
            raise SystemExit(
                f"ERROR: Invalid repository symbolic link: {entry.name}"
            )

        inventory[entry.name] = {
            "type": "symlink",
            "target": target
        }

    elif entry.is_file():

        digest = hashlib.sha256()

        with entry.open("rb") as stream:

            for block in iter(
                lambda: stream.read(1024 * 1024), b""
            ):
                digest.update(block)

        inventory[entry.name] = {
            "type": "file",
            "size": entry.stat().st_size,
            "sha256": digest.hexdigest()
        }

    else:
        raise SystemExit(
            f"ERROR: Unexpected repository entry: {entry.name}"
        )

serialized = json.dumps(
    inventory, sort_keys=True, indent=2
) + "\n"

actual = "sha256-" + hashlib.sha256(
    serialized.encode()
).hexdigest()

if actual != expected:
    raise SystemExit(
        "ERROR: Build repository snapshot integrity mismatch."
    )

print("Build repository snapshot integrity: PASS")
PYCHECK
}

verify_repository_snapshot || exit 1

echo "Repository generation: $REPOSITORY_GENERATION"
echo "Repository snapshot: $REPO_DIR"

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

printf '%s\n' "$REPOSITORY_GENERATION" \
    > "$SESSION/repository-generation"

echo "[STAGE] Production signing trust initialization"

bash "$PROJECT_ROOT/scripts/initialize-production-trust.sh"

bash "$PROJECT_ROOT/scripts/prepare-config.sh" \
    "$SESSION" "$REPO_DIR"

test -s "$SESSION/pacman.conf"

echo "[STAGE] ISO dependency preflight"

bash "$PROJECT_ROOT/scripts/validate-iso-dependencies.sh" \
    "$SESSION/pacman.conf" \
    "$REPO_DIR" \
    "$PROJECT_ROOT/profile/packages.x86_64"


test ! -e "$SESSION/work"
test ! -L "$SESSION/work"

catyos_transition_iso_session \
    "$PROJECT_ROOT" "$SESSION" BUILDING

# Prevent stale custom packages from reaching Pacman.

echo "[STAGE] Container custom package cache validation"

test ! -e /var/lib/pacman/db.lck

python3 "$PROJECT_ROOT/scripts/custom-cache-validator.py" \
    "$REPO_DIR" /var/cache/pacman/pkg || exit 1

echo "[STAGE] ArchISO image generation"

# Preserve complete native ArchISO output.

mkarchiso -v \
    -C "$SESSION/pacman.conf" \
    -w "$SESSION/work" \
    -o "$SESSION/output" \
    "$PROJECT_ROOT/profile" \
    2>&1 | tee "$SESSION/build.log"

echo "[STAGE] Final repository snapshot verification"

verify_repository_snapshot || exit 1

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
