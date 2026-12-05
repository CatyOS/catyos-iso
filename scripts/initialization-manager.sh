#!/usr/bin/env bash

catyos_get_container_identity() (
    set -euo pipefail

    local container="${1:?Container required}"
    shift

    local identity

    identity="$("$@" inspect \
        --type container \
        --format '{{.Id}}' \
        "$container")" || exit 1

    if [[ ! "$identity" =~ ^[a-f0-9]{64}$ ]]; then
        echo "ERROR: Invalid container identity." >&2
        exit 1
    fi

    printf '%s\n' "$identity"
)

catyos_verify_container_identity() (
    set -euo pipefail

    local container="${1:?Container required}"
    local expected="${2:?Expected identity required}"

    shift 2

    local actual

    actual="$(catyos_get_container_identity \
        "$container" "$@")" || exit 1

    if [[ "$actual" != "$expected" ]]; then
        echo "ERROR: Container identity mismatch." >&2
        echo "Expected: $expected" >&2
        echo "Actual:   $actual" >&2
        exit 1
    fi

    echo "$container: Container identity PASS"
)

catyos_generate_environment_fingerprint() (
    set -euo pipefail

    local project="${1:?Project root required}"

    cd "$project" || exit 1

    local -a manifests=(
        config/container-image.lock
        config/repository-snapshot.lock
        config/dependencies.lock
        config/installation-reasons.lock
    )

    local manifest

    for manifest in "${manifests[@]}"; do
        if [[ ! -s "$manifest" ]]; then
            echo "ERROR: Missing manifest: $manifest" >&2
            exit 1
        fi
    done

    sha256sum "${manifests[@]}" \
        | sha256sum \
        | awk '{print $1}'
)

catyos_validate_initialization_record() (
    set -euo pipefail

    local record="${1:?State record required}"
    local identity="${2:?Container identity required}"
    local fingerprint="${3:?Fingerprint required}"
    local state="${4:?Expected state required}"

    python3 - "$record" "$identity" "$fingerprint" "$state" <<'PYTHON'
from pathlib import Path
import re
import sys

record = Path(sys.argv[1])
identity, fingerprint, state = sys.argv[2:]

if not re.fullmatch(r"[a-f0-9]{64}", identity):
    raise SystemExit("ERROR: Invalid container identity.")

if not re.fullmatch(r"[a-f0-9]{64}", fingerprint):
    raise SystemExit("ERROR: Invalid environment fingerprint.")

if state not in ("incomplete", "ready"):
    raise SystemExit("ERROR: Invalid initialization state.")

expected = (
    f"container_id={identity}\n"
    f"environment_sha256={fingerprint}\n"
    f"state={state}\n"
)

if not record.is_file():
    raise SystemExit("ERROR: Initialization record missing.")

if record.read_text() != expected:
    raise SystemExit("ERROR: Initialization record mismatch.")

print("Initialization record: PASS")
PYTHON
)

catyos_write_initialization_state() (
    set -euo pipefail

    local container="${1:?Container required}"
    local identity="${2:?Container identity required}"
    local fingerprint="${3:?Fingerprint required}"
    local state="${4:?State required}"

    shift 4

    local -a runtime=("$@")
    local temporary

    temporary="$(mktemp -d)" || exit 1
    trap 'rm -rf -- "$temporary"' EXIT

    catyos_verify_container_identity \
        "$container" "$identity" "${runtime[@]}" || exit 1

    printf 'container_id=%s\nenvironment_sha256=%s\nstate=%s\n' \
        "$identity" "$fingerprint" "$state" \
        > "$temporary/state" || exit 1

    catyos_validate_initialization_record \
        "$temporary/state" "$identity" "$fingerprint" "$state" \
        || exit 1

    "${runtime[@]}" exec -i --user 0 "$identity" \
        bash -ec '
            umask 077

            directory="/var/lib/catyos-builder"

            mkdir -p "$directory"
            chmod 700 "$directory"

            temporary="$(mktemp "$directory/.state.XXXXXX")"

            trap '\''rm -f -- "$temporary"'\'' EXIT

            cat > "$temporary"

            test -s "$temporary"

            # Enforce guarded initialization transitions.

            record="$directory/initialization.state"

            test ! -L "$directory"
            test ! -L "$record"
            test ! -L "$directory/.state.lock"

            exec 7>"$directory/.state.lock"
            flock -x 7

            requested="$(sed -n "3s/^state=//p" "$temporary")"

            case "$requested" in

                incomplete)

                    if [[ -e "$record" ]]; then
                        echo "ERROR: Initialization record already exists." >&2
                        exit 1
                    fi

                    ;;

                ready)

                    if [[ ! -f "$record" ]]; then
                        echo "ERROR: Missing incomplete initialization record." >&2
                        exit 1
                    fi

                    if ! sed "3s/^state=ready$/state=incomplete/" \
                        "$temporary" | cmp -s - "$record"
                    then
                        echo "ERROR: Invalid initialization state transition." >&2
                        exit 1
                    fi

                    ;;

                *)

                    echo "ERROR: Unsupported initialization state." >&2
                    exit 1

                    ;;

            esac

            echo "Initialization state transition: PASS"

            chmod 600 "$temporary"

            mv -f -- "$temporary" \
                "$directory/initialization.state"
        ' < "$temporary/state" || exit 1

    "${runtime[@]}" exec --user 0 "$identity" \
        cat /var/lib/catyos-builder/initialization.state \
        > "$temporary/actual" || exit 1

    cmp "$temporary/state" "$temporary/actual" || exit 1

    echo "$container: Initialization state stored."
)

catyos_verify_builder_environment() (
    set -euo pipefail

    local container="${1:?Container required}"
    local project="${2:?Project root required}"

    shift 2

    local -a runtime=("$@")
    local identity image fingerprint temporary

    source "$project/scripts/container-manager.sh" || exit 1
    source "$project/scripts/dependency-manager.sh" || exit 1
    source "$project/scripts/reconstruction-manager.sh" || exit 1

    identity="$(catyos_get_container_identity \
        "$container" "${runtime[@]}")" || exit 1

    image="$(cat "$project/config/container-image.lock")" || exit 1

    fingerprint="$(catyos_generate_environment_fingerprint \
        "$project")" || exit 1

    catyos_verify_container_image \
        "$identity" "$image" "${runtime[@]}" || exit 1

    # Verify actual snapshot configuration against the approved lock.
    source "$project/scripts/snapshot-manager.sh" || exit 1

    temporary="$(mktemp -d)" || exit 1
    trap 'rm -rf -- "$temporary"' EXIT

    catyos_generate_snapshot_pacman_config \
        "$project/config/repository-snapshot.lock" \
        > "$temporary/expected" || exit 1

    if ! "${runtime[@]}" exec --user 0 "$identity" bash -ec '
        target=/etc/catyos-pacman.conf
        test ! -L "$target"
        test -f "$target"
        cat "$target"
    ' > "$temporary/actual"; then
        echo "ERROR: Builder snapshot configuration unavailable or invalid." >&2
        exit 1
    fi

    if ! cmp -s "$temporary/expected" "$temporary/actual"; then
        echo "ERROR: Builder snapshot configuration differs from approved lock." >&2
        exit 1
    fi

    echo "$container: Snapshot configuration integrity PASS"

    catyos_manage_dependencies \
        --check "$identity" \
        "$project/config/dependencies.lock" \
        "${runtime[@]}" || exit 1

    catyos_verify_installation_reasons \
        "$identity" \
        "$project/config/installation-reasons.lock" \
        "${runtime[@]}" || exit 1

    catyos_verify_container_identity \
        "$container" "$identity" "${runtime[@]}" || exit 1

    test "$fingerprint" = "$(catyos_generate_environment_fingerprint \
        "$project")" || exit 1

    echo "$container: Approved environment verification PASS"
)

catyos_require_builder_ready() (
    set -euo pipefail

    local container="${1:?Container required}"
    local project="${2:?Project root required}"

    shift 2

    local -a runtime=("$@")
    local identity fingerprint temporary

    identity="$(catyos_get_container_identity \
        "$container" "${runtime[@]}")" || exit 1

    fingerprint="$(catyos_generate_environment_fingerprint \
        "$project")" || exit 1

    temporary="$(mktemp -d)" || exit 1
    trap 'rm -rf -- "$temporary"' EXIT

    if ! "${runtime[@]}" exec --user 0 "$identity" \
        cat /var/lib/catyos-builder/initialization.state \
        > "$temporary/state"
    then
        echo "ERROR: Builder initialization record unavailable." >&2
        exit 1
    fi

    catyos_validate_initialization_record \
        "$temporary/state" "$identity" "$fingerprint" ready \
        || exit 1

    catyos_verify_builder_environment \
        "$identity" "$project" "${runtime[@]}" || exit 1

    catyos_verify_container_identity \
        "$container" "$identity" "${runtime[@]}" || exit 1

    test "$fingerprint" = "$(catyos_generate_environment_fingerprint \
        "$project")" || exit 1

    echo "$container: Builder readiness PASS"
)


# Classify an existing builder initialization record.

catyos_classify_builder_initialization() (
    set -euo pipefail

    local identity="${1:?Container identity required}"
    local fingerprint="${2:?Fingerprint required}"

    shift 2

    local -a runtime=("$@")
    local temporary

    temporary="$(mktemp)" || exit 1
    trap 'rm -f -- "$temporary"' EXIT

    "${runtime[@]}" exec --user 0 "$identity" bash -ec '
        directory=/var/lib/catyos-builder
        record="$directory/initialization.state"

        if [[ ! -e "$record" && ! -L "$record" ]]; then
            echo "ERROR: Initialization record missing." >&2
            exit 1
        fi

        test ! -L "$directory"
        test ! -L "$record"
        test -f "$record"

        cat "$record"
    ' > "$temporary" || exit 1

    for state in ready incomplete
    do
        if catyos_validate_initialization_record \
            "$temporary" "$identity" "$fingerprint" "$state" \
            >/dev/null 2>&1
        then
            printf '%s\n' "$state"
            exit 0
        fi
    done

    python3 - "$temporary" "$identity" "$fingerprint" <<'PYTHON'
from pathlib import Path
import re
import sys

record = Path(sys.argv[1]).read_text()
identity, fingerprint = sys.argv[2:]

match = re.fullmatch(
    r"container_id=([a-f0-9]{64})\n"
    r"environment_sha256=([a-f0-9]{64})\n"
    r"state=(ready|incomplete)\n",
    record
)

if not match:
    raise SystemExit("ERROR: Malformed initialization record.")

if match.group(1) != identity:
    raise SystemExit("ERROR: Initialization container identity mismatch.")

if match.group(2) != fingerprint:
    raise SystemExit("ERROR: Initialization environment fingerprint mismatch.")

raise SystemExit("ERROR: Initialization record validation failed.")
PYTHON

    exit 1
)
