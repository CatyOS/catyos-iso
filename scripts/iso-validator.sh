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

    echo "===== ISO STRUCTURAL VALIDATION PASSED ====="

)
