#!/usr/bin/env bash

# CatyOS ISO structural validation.

catyos_validate_iso_image() (
    set -euo pipefail

    local artifact="${1:?ISO artifact required}"

    local temporary required

    test -f "$artifact" || exit 1
    test ! -L "$artifact" || exit 1
    test -s "$artifact" || exit 1

    command -v xorriso >/dev/null || exit 1
    command -v python3 >/dev/null || exit 1

    export LC_ALL=C

    temporary="$(mktemp -d)" || exit 1

    trap 'rm -rf -- "$temporary"' EXIT

    echo "===== VALIDATING ISO STRUCTURE ====="

    xorriso \
        -abort_on FAILURE \
        -indev "$artifact" \
        -pvd_info \
        > "$temporary/volume.txt" 2>&1 || {

        cat "$temporary/volume.txt" >&2
        exit 1

    }

    grep -Eq \
        'Volume Id[[:space:]]*:[[:space:]]*CATYOS_[0-9]{6}' \
        "$temporary/volume.txt" || {

        echo "ERROR: Unexpected ISO volume identifier." >&2
        cat "$temporary/volume.txt" >&2
        exit 1

    }

    echo "ISO volume metadata: PASS"

    echo "===== VALIDATING BOOT METADATA ====="

    xorriso \
        -abort_on FAILURE \
        -indev "$artifact" \
        -report_el_torito plain \
        > "$temporary/boot.txt" 2>&1 || exit 1

    python3 - "$temporary/boot.txt" <<'PYTHON' || exit 1
from pathlib import Path
import re
import sys

text = Path(sys.argv[1]).read_text()

entries = re.findall(
    r"(?m)^El Torito boot img\s*:\s*\d+\s+(\S+)\s+(\S+)",
    text
)

bootable = {
    platform
    for platform, enabled in entries
    if enabled == "y"
}

if not {"BIOS", "UEFI"}.issubset(bootable):
    raise SystemExit(
        "ERROR: Required BIOS and UEFI boot entries missing."
    )

print("BIOS boot metadata: PASS")
print("UEFI boot metadata: PASS")
PYTHON

    echo "===== VALIDATING REQUIRED SYSTEM FILES ====="

    for required in \
        /arch/boot/x86_64/vmlinuz-linux \
        /arch/boot/x86_64/initramfs-linux.img \
        /arch/x86_64/airootfs.sfs
    do

        xorriso \
            -abort_on FAILURE \
            -indev "$artifact" \
            -find "$required" \
            -type f \
            -exec echo -- \
            > "$temporary/files.txt" \
            2> "$temporary/errors.txt" || {

            cat "$temporary/errors.txt" >&2
            exit 1

        }

        if ! grep -Fxq "$required" "$temporary/files.txt" &&
           ! grep -Fxq "'$required'" "$temporary/files.txt"
        then

            echo "ERROR: Required ISO file missing: $required" >&2

            exit 1

        fi

        echo "$required: PASS"

    done


    echo "===== VALIDATING ROOT FILESYSTEM PERMISSIONS ====="

    command -v unsquashfs >/dev/null || {
        echo "ERROR: unsquashfs is required." >&2
        exit 1
    }

    local project_root profile_path

    project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    profile_path="$project_root/profile/profiledef.sh"

    test -f "$profile_path" || exit 1

    (
        declare -gA file_permissions=()
        source "$profile_path"

        for required in "${!file_permissions[@]}"; do
            printf '%s\t%s\n' \
                "$required" "${file_permissions[$required]}"
        done
    ) > "$temporary/permissions.tsv"

    test -s "$temporary/permissions.tsv" || {
        echo "ERROR: No filesystem permission declarations loaded." >&2
        exit 1
    }

    xorriso \
        -abort_on FAILURE \
        -osirrox on \
        -indev "$artifact" \
        -extract /arch/x86_64/airootfs.sfs \
        "$temporary/airootfs.sfs" \
        > "$temporary/extraction.log" 2>&1 || {
        cat "$temporary/extraction.log" >&2
        exit 1
    }

    test -s "$temporary/airootfs.sfs" || exit 1

    unsquashfs -lln "$temporary/airootfs.sfs" \
        > "$temporary/filesystem.txt" || exit 1

    python3 - \
        "$temporary/permissions.tsv" \
        "$temporary/filesystem.txt" <<'PYPERMISSIONS' || exit 1
from pathlib import Path
import stat
import sys

requirements = {}

for line in Path(sys.argv[1]).read_text().splitlines():
    path, permissions = line.split("\t", 1)
    uid, gid, mode = permissions.split(":")

    requirements[path] = (
        int(uid),
        int(gid),
        int(mode, 8)
    )

actual = {}


def parse_mode(value):

    mode = 0

    for offset, bit in enumerate(
        (0o400, 0o200, 0o100,
         0o040, 0o020, 0o010,
         0o004, 0o002, 0o001)
    ):
        if value[offset + 1] in "rwxst":
            mode |= bit

    if value[3] in "sS":
        mode |= stat.S_ISUID

    if value[6] in "sS":
        mode |= stat.S_ISGID

    if value[9] in "tT":
        mode |= stat.S_ISVTX

    return mode


for line in Path(sys.argv[2]).read_text().splitlines():

    fields = line.split(maxsplit=5)

    if len(fields) != 6:
        continue

    mode, owner, size, date, time, path = fields

    if len(mode) != 10 or "/" not in owner:
        continue

    if not path.startswith("squashfs-root/"):
        continue

    path = "/" + path.removeprefix("squashfs-root/")

    if mode.startswith("l"):
        path = path.split(" -> ", 1)[0]

    uid, gid = owner.split("/", 1)

    actual[path] = (
        int(uid),
        int(gid),
        parse_mode(mode)
    )


failures = []

for path, expected in sorted(requirements.items()):

    if path not in actual:
        failures.append(f"{path}: missing from filesystem")
        continue

    observed = actual[path]

    if observed != expected:
        failures.append(
            f"{path}: expected "
            f"{expected[0]}:{expected[1]}:{expected[2]:04o}, "
            f"found "
            f"{observed[0]}:{observed[1]}:{observed[2]:04o}"
        )
    else:
        print(
            f"[PASS] {path} "
            f"({observed[0]}:{observed[1]}:{observed[2]:04o})"
        )

if failures:

    for failure in failures:
        print(f"[FAIL] {failure}", file=sys.stderr)

    raise SystemExit(
        "ERROR: ISO filesystem permission validation failed."
    )

print("Root filesystem permission validation: PASS")

PYPERMISSIONS

    rm -f -- "$temporary/airootfs.sfs"

    echo "===== ISO STRUCTURAL VALIDATION PASSED ====="

)
