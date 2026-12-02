#!/usr/bin/env bash

# Incremental Pacman cache synchronization.

catyos_export_pacman_cache_incremental() (
    set -euo pipefail

    local container="${1:?Container required}"
    local workspace="${2:?Workspace required}"
    local category="${3:?Cache category required}"

    shift 3

    local -a runtime=("$@")

    local project manager destination temporary

    case "$category" in

        package-builder)
            project="$workspace/catyos-packages"
            ;;

        iso-builder)
            project="$workspace/catyos-iso"
            ;;

        *)
            echo "ERROR: Invalid cache category." >&2
            exit 1
            ;;

    esac

    manager="$project/scripts/cache-inventory.py"

    test -s "$manager" || exit 1

    source "$project/scripts/cache-manager.sh" || exit 1

    destination="$(
        catyos_get_cache_directory "$workspace" "$category"
    )" || exit 1

    temporary="$(mktemp -d "$destination/.sync.XXXXXX")" \
        || exit 1

    trap 'rm -rf -- "$temporary"' EXIT

    echo "Generating host cache inventory..."

    python3 "$manager" inventory "$destination" \
        > "$temporary/host.json" || exit 1

    echo "Generating container cache inventory..."

    "${runtime[@]}" exec -i --user 0 "$container" \
        python3 - inventory /var/cache/pacman/pkg \
        < "$manager" \
        > "$temporary/container.json" || exit 1

    python3 "$manager" compare \
        "$temporary/container.json" \
        "$temporary/host.json" \
        > "$temporary/comparison.json" || exit 1

    python3 - "$temporary" <<'PYTHON' || exit 1
import json
import sys
from pathlib import Path

root = Path(sys.argv[1])

data = json.loads(
    (root / "comparison.json").read_text()
)

print(f"Identical entries: {len(data['identical'])}")
print(f"Missing entries: {len(data['missing'])}")
print(f"Conflicting entries: {len(data['conflicting'])}")

if data["conflicting"]:

    for name in data["conflicting"]:
        print(f"Conflict: {name}", file=sys.stderr)

    raise SystemExit("ERROR: Cache conflicts detected.")

with (root / "missing.list").open("wb") as output:

    for name in data["missing"]:

        output.write(name.encode() + b"\0")

PYTHON

    if [[ ! -s "$temporary/missing.list" ]]; then

        echo "Cache already synchronized."
        echo "Transferred archive entries: 0"

        exit 0

    fi

    "${runtime[@]}" exec -i --user 0 "$container" \
        tar -C /var/cache/pacman/pkg \
            --null \
            --verbatim-files-from \
            --files-from=- \
            -cf - \
        < "$temporary/missing.list" \
        > "$temporary/incremental.tar" || exit 1

    python3 - "$temporary" "$destination" <<'PYTHON' || exit 1
import hashlib
import json
import os
import shutil
import sys
import tarfile
from pathlib import Path

root = Path(sys.argv[1])
destination = Path(sys.argv[2])

expected = json.loads(
    (root / "container.json").read_text()
)

comparison = json.loads(
    (root / "comparison.json").read_text()
)

missing = set(comparison["missing"])

staging = root / "verified"
staging.mkdir()

received = set()

with tarfile.open(root / "incremental.tar", "r:") as archive:

    for member in archive:

        name = member.name

        if (
            name not in missing
            or name in received
            or not member.isfile()
            or member.size != expected[name]["size"]
        ):
            raise SystemExit(
                f"ERROR: Invalid transfer entry: {name}"
            )

        source = archive.extractfile(member)

        if source is None:
            raise SystemExit("ERROR: Missing archive data.")

        staged = staging / name

        with source, staged.open("xb") as output:
            shutil.copyfileobj(source, output)

        checksum = hashlib.sha256()

        with staged.open("rb") as stream:

            for block in iter(
                lambda: stream.read(1024 * 1024), b""
            ):
                checksum.update(block)

        if checksum.hexdigest() != expected[name]["sha256"]:

            raise SystemExit(
                f"ERROR: Transfer checksum mismatch: {name}"
            )

        if staged.stat().st_size != expected[name]["size"]:

            raise SystemExit(
                f"ERROR: Transfer size mismatch: {name}"
            )

        received.add(name)

if received != missing:
    raise SystemExit("ERROR: Incomplete cache transfer.")

# Validate all destinations before activation.

for name in sorted(received):

    if os.path.lexists(destination / name):

        raise SystemExit(
            f"ERROR: Cache destination already exists: {name}"
        )

# Preserve existing files without overwriting.

for name in sorted(received):

    staged = staging / name

    staged.chmod(0o600)

    os.link(staged, destination / name)

print(f"Transferred archive entries: {len(received)}")

print("Incremental cache synchronization: PASS")

PYTHON

)

