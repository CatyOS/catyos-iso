#!/usr/bin/env bash

catyos_generate_installation_plan() (
    set -euo pipefail

    local dependencies="${1:?Dependency manifest required}"
    local reasons="${2:?Installation reason manifest required}"
    local mode="${3:?Output mode required}"

    python3 - "$dependencies" "$reasons" "$mode" <<'PY'
from pathlib import Path
import re
import sys

dependencies = Path(sys.argv[1])
reasons = Path(sys.argv[2])
mode = sys.argv[3]

packages = {}
installation_reasons = {}

for line in dependencies.read_text().splitlines():

    fields = line.split()

    if len(fields) != 2:
        raise SystemExit(f"ERROR: Invalid dependency entry: {line}")

    name, version = fields

    if not re.fullmatch(r"[a-zA-Z0-9@._+][a-zA-Z0-9@._+-]*", name):
        raise SystemExit(f"ERROR: Invalid package name: {name}")

    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9._+:-]*", version):
        raise SystemExit(f"ERROR: Invalid package version: {version}")

    if name in packages:
        raise SystemExit(f"ERROR: Duplicate package: {name}")

    packages[name] = version

for line in reasons.read_text().splitlines():

    fields = line.split()

    if len(fields) != 2:
        raise SystemExit(f"ERROR: Invalid installation reason: {line}")

    name, reason = fields

    if reason not in ("explicit", "dependency"):
        raise SystemExit(f"ERROR: Invalid reason: {line}")

    if name in installation_reasons:
        raise SystemExit(f"ERROR: Duplicate reason entry: {name}")

    installation_reasons[name] = reason

if not packages:
    raise SystemExit("ERROR: Empty dependency inventory.")

if set(packages) != set(installation_reasons):
    raise SystemExit("ERROR: Dependency and reason manifests differ.")

if mode == "--targets":

    for name in sorted(packages):
        print(f"{name}={packages[name]}")

elif mode in ("--explicit", "--dependency"):

    reason = mode.removeprefix("--")

    for name in sorted(packages):
        if installation_reasons[name] == reason:
            print(name)

else:
    raise SystemExit(f"ERROR: Unsupported output mode: {mode}")
PY
)

catyos_validate_repository_inventory() (
    set -euo pipefail

    local manifest="${1:?Dependency manifest required}"
    local database="${2:?Repository inventory required}"

    python3 - "$manifest" "$database" <<'PYTHON'
from pathlib import Path
from collections import defaultdict
import sys

manifest = Path(sys.argv[1])
database = Path(sys.argv[2])

available = defaultdict(set)
expected = {}

for line in database.read_text().splitlines():

    fields = line.split()

    if len(fields) < 3:
        raise SystemExit(f"ERROR: Invalid repository entry: {line}")

    repo, name, version = fields[:3]

    if repo not in ("core", "extra"):
        raise SystemExit(f"ERROR: Unexpected repository: {repo}")

    available[name].add(version)

for line in manifest.read_text().splitlines():

    fields = line.split()

    if len(fields) != 2:
        raise SystemExit(f"ERROR: Invalid manifest entry: {line}")

    name, version = fields

    if name in expected:
        raise SystemExit(f"ERROR: Duplicate package: {name}")

    expected[name] = version

if not expected or not available:
    raise SystemExit("ERROR: Empty package inventory.")

errors = []

for name, version in expected.items():

    versions = available.get(name, set())

    if versions != {version}:
        errors.append(
            f"{name}: expected={version}, "
            f"available={','.join(sorted(versions)) or 'missing'}"
        )

if errors:
    for error in errors:
        print(error, file=sys.stderr)

    raise SystemExit("ERROR: Repository inventory mismatch.")

print(f"Exact repository versions verified: {len(expected)}")
PYTHON
)

catyos_validate_transaction_inventory() (
    set -euo pipefail

    local manifest="${1:?Dependency manifest required}"
    local transaction="${2:?Transaction inventory required}"
    local temporary

    temporary="$(mktemp -d)" || exit 1

    trap 'rm -rf -- "$temporary"' EXIT

    test -s "$manifest" || exit 1
    test -s "$transaction" || exit 1

    LC_ALL=C sort "$manifest" \
        > "$temporary/expected" || exit 1

    LC_ALL=C sort "$transaction" \
        > "$temporary/actual" || exit 1

    if ! cmp -s "$temporary/expected" "$temporary/actual"; then

        echo "ERROR: Transaction differs from approved inventory." >&2

        diff -u \
            "$temporary/expected" \
            "$temporary/actual" >&2 || true

        exit 1
    fi

    echo "Exact transaction inventory: PASS"
)

catyos_verify_installation_reasons() (
    set -euo pipefail

    local container="${1:?Container required}"
    local manifest="${2:?Reason manifest required}"

    shift 2

    local -a runtime=("$@")
    local temporary

    temporary="$(mktemp -d)" || exit 1
    trap 'rm -rf -- "$temporary"' EXIT

    test -s "$manifest" || exit 1

    "${runtime[@]}" exec "$container" pacman -Qqe \
        > "$temporary/explicit" || exit 1

    "${runtime[@]}" exec "$container" pacman -Qqd \
        > "$temporary/dependency" || exit 1

    {
        awk '{print $0, "explicit"}' "$temporary/explicit"
        awk '{print $0, "dependency"}' "$temporary/dependency"
    } > "$temporary/actual" || exit 1

    LC_ALL=C sort "$temporary/actual" \
        > "$temporary/actual.sorted" || exit 1

    LC_ALL=C sort "$manifest" \
        > "$temporary/expected" || exit 1

    if ! cmp -s \
        "$temporary/expected" "$temporary/actual.sorted"
    then
        echo "ERROR: Installation reason drift detected." >&2

        diff -u \
            "$temporary/expected" \
            "$temporary/actual.sorted" >&2 || true

        exit 1
    fi

    echo "$container: Installation reasons PASS"
)

catyos_reconstruct_dependencies() (
    set -euo pipefail

    local authorization="${1:?Authorization required}"
    local container="${2:?Container required}"
    local project="${3:?Project root required}"

    shift 3

    local -a runtime=("$@")
    local -a targets explicit dependencies

    local manifest="$project/config/dependencies.lock"
    local reasons="$project/config/installation-reasons.lock"
    local snapshot="$project/config/repository-snapshot.lock"
    local config="/etc/catyos-pacman.conf"

    local temporary image

    if [[ "$authorization" != "--fresh-initialization" ]]; then
        echo "ERROR: Fresh initialization authorization required." >&2
        exit 1
    fi

    temporary="$(mktemp -d)" || exit 1
    trap 'rm -rf -- "$temporary"' EXIT

    source "$project/scripts/container-manager.sh" || exit 1
    source "$project/scripts/dependency-manager.sh" || exit 1
    source "$project/scripts/snapshot-manager.sh" || exit 1


    # Enforce incomplete initialization state.

    source "$project/scripts/initialization-manager.sh" || exit 1

    local identity fingerprint

    identity="$(catyos_get_container_identity \
        "$container" "${runtime[@]}")" || exit 1

    if [[ "$container" != "$identity" ]]; then
        echo "ERROR: Reconstruction requires a full container ID." >&2
        exit 1
    fi

    fingerprint="$(catyos_generate_environment_fingerprint \
        "$project")" || exit 1

    "${runtime[@]}" exec --user 0 "$identity" \
        cat /var/lib/catyos-builder/initialization.state \
        > "$temporary/initialization.state" || exit 1

    catyos_validate_initialization_record \
        "$temporary/initialization.state" \
        "$identity" "$fingerprint" incomplete || exit 1

    "${runtime[@]}" exec --user 0 "$identity" \
        bash -ec '
            test "$(id -u)" -eq 0
            test ! -e /var/lib/pacman/db.lck
        ' || exit 1


    # Serialize dependency reconstruction.

    local lock_directory

    lock_directory="$(dirname "$project")/.catyos-locks"

    mkdir -p "$lock_directory" || exit 1

    exec 8>"$lock_directory/$identity.reconstruction.lock" || exit 1

    flock -n -x 8 || {
        echo "ERROR: Reconstruction already running." >&2
        exit 1
    }

    # Revalidate authorization after acquiring the lock.

    "${runtime[@]}" exec --user 0 "$identity" \
        cat /var/lib/catyos-builder/initialization.state \
        > "$temporary/initialization.state" || exit 1

    catyos_validate_initialization_record \
        "$temporary/initialization.state" \
        "$identity" "$fingerprint" incomplete || exit 1

    echo "Reconstruction authorization: PASS"

    image="$(cat "$project/config/container-image.lock")" || exit 1

    catyos_verify_container_image \
        "$container" "$image" "${runtime[@]}" || exit 1

    catyos_generate_installation_plan \
        "$manifest" "$reasons" --targets \
        > "$temporary/versioned-targets" || exit 1

    cut -d= -f1 "$temporary/versioned-targets" \
        > "$temporary/names" || exit 1

    catyos_generate_installation_plan \
        "$manifest" "$reasons" --explicit \
        > "$temporary/explicit" || exit 1

    catyos_generate_installation_plan \
        "$manifest" "$reasons" --dependency \
        > "$temporary/dependency" || exit 1

    mapfile -t targets < "$temporary/names"
    mapfile -t explicit < "$temporary/explicit"
    mapfile -t dependencies < "$temporary/dependency"

    test "${#targets[@]}" -gt 0 || exit 1

    catyos_generate_snapshot_pacman_config \
        "$snapshot" > "$temporary/expected.conf" || exit 1

    "${runtime[@]}" exec "$container" cat "$config" \
        > "$temporary/actual.conf" || exit 1

    if ! cmp -s \
        "$temporary/expected.conf" "$temporary/actual.conf"
    then
        echo "ERROR: Unapproved Pacman configuration." >&2
        exit 1
    fi

    "${runtime[@]}" exec "$container" pacman -Qq \
        > "$temporary/installed" || exit 1

    LC_ALL=C sort -u "$temporary/installed" \
        > "$temporary/installed.sorted" || exit 1

    LC_ALL=C sort -u "$temporary/names" \
        > "$temporary/approved.sorted" || exit 1

    LC_ALL=C comm -23 \
        "$temporary/installed.sorted" \
        "$temporary/approved.sorted" \
        > "$temporary/unexpected" || exit 1

    if [[ -s "$temporary/unexpected" ]]; then
        echo "ERROR: Unexpected base-image packages:" >&2
        cat "$temporary/unexpected" >&2
        exit 1
    fi


    # Validate base-image package versions.

    "${runtime[@]}" exec --user 0 "$identity" \
        pacman -Q > "$temporary/base-inventory" || exit 1

    python3 - "$manifest" "$temporary/base-inventory" \
        > "$temporary/version-comparison" <<'PYTHON' || exit 1
from pathlib import Path
import sys

def load_inventory(path):
    inventory = {}

    for line in Path(path).read_text().splitlines():
        fields = line.split()

        if len(fields) != 2:
            raise SystemExit("ERROR: Invalid inventory entry.")

        name, version = fields

        if name in inventory:
            raise SystemExit(f"ERROR: Duplicate package: {name}")

        inventory[name] = version

    if not inventory:
        raise SystemExit("ERROR: Empty package inventory.")

    return inventory

approved = load_inventory(sys.argv[1])
installed = load_inventory(sys.argv[2])

for name, version in sorted(installed.items()):
    if name not in approved:
        raise SystemExit(f"ERROR: Unexpected base package: {name}")

    print(name, version, approved[name])
PYTHON

    "${runtime[@]}" exec -i --user 0 "$identity" \
        bash -ec '
            command -v vercmp >/dev/null

            count=0

            while read -r name installed approved; do

                result="$(vercmp "$installed" "$approved")"

                case "$result" in
                    -1|0)
                        ;;
                    1)
                        echo "ERROR: Base package newer than baseline: $name" >&2
                        echo "Installed: $installed" >&2
                        echo "Approved: $approved" >&2
                        exit 1
                        ;;
                    *)
                        echo "ERROR: Unexpected version comparison." >&2
                        exit 1
                        ;;
                esac

                count=$((count + 1))

            done

            test "$count" -gt 0

            echo "Validated base package versions: $count"
        ' < "$temporary/version-comparison" || exit 1

    echo "Base-image version compatibility: PASS"

    echo "Synchronizing approved snapshot databases..."

    "${runtime[@]}" exec "$container" \
        pacman --config "$config" -Syy --noconfirm || exit 1

    "${runtime[@]}" exec "$container" \
        pacman --config "$config" -Sl core extra \
        > "$temporary/repository" || exit 1

    catyos_validate_repository_inventory \
        "$manifest" "$temporary/repository" || exit 1

    echo "Validating complete installation transaction..."

    "${runtime[@]}" exec "$container" \
        pacman --config "$config" -Su --print \
        --print-format '%n %v' \
        --noconfirm \
        -- "${targets[@]}" \
        > "$temporary/transaction" || exit 1

    catyos_validate_transaction_inventory \
        "$manifest" "$temporary/transaction" || exit 1


    # Revalidate environment before installation.

    test "$fingerprint" = \
        "$(catyos_generate_environment_fingerprint "$project")" \
        || exit 1

    catyos_verify_container_identity \
        "$container" "$identity" "${runtime[@]}" || exit 1

    "${runtime[@]}" exec --user 0 "$identity" \
        cat /var/lib/catyos-builder/initialization.state \
        > "$temporary/initialization.state" || exit 1

    catyos_validate_initialization_record \
        "$temporary/initialization.state" \
        "$identity" "$fingerprint" incomplete || exit 1

    "${runtime[@]}" exec --user 0 "$identity" \
        bash -ec 'test ! -e /var/lib/pacman/db.lck' || exit 1

    echo "Installing approved dependency inventory..."

    "${runtime[@]}" exec "$container" \
        pacman --config "$config" -Su \
        --noconfirm \
        -- "${targets[@]}" || exit 1

    catyos_manage_dependencies \
        --check "$container" "$manifest" \
        "${runtime[@]}" || exit 1

    echo "Restoring package installation reasons..."

    if ((${#dependencies[@]} > 0)); then

        "${runtime[@]}" exec "$container" \
            pacman -D --asdeps \
            -- "${dependencies[@]}" || exit 1

    fi

    if ((${#explicit[@]} > 0)); then

        "${runtime[@]}" exec "$container" \
            pacman -D --asexplicit \
            -- "${explicit[@]}" || exit 1

    fi

    catyos_manage_dependencies \
        --check "$container" "$manifest" \
        "${runtime[@]}" || exit 1

    catyos_verify_installation_reasons \
        "$container" "$reasons" \
        "${runtime[@]}" || exit 1


    # Validate final reconstruction environment.

    test "$fingerprint" = \
        "$(catyos_generate_environment_fingerprint "$project")" \
        || exit 1

    catyos_verify_container_identity \
        "$container" "$identity" "${runtime[@]}" || exit 1

    "${runtime[@]}" exec --user 0 "$identity" \
        cat /var/lib/catyos-builder/initialization.state \
        > "$temporary/initialization.state" || exit 1

    catyos_validate_initialization_record \
        "$temporary/initialization.state" \
        "$identity" "$fingerprint" incomplete || exit 1

    echo "Final reconstruction environment: PASS"

    echo "$container: Dependency reconstruction complete."
)
