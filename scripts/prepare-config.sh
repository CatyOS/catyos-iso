#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$PROJECT_ROOT/localrepo"
# Support isolated ISO session configuration.

BUILD_DIR="${1:-$PROJECT_ROOT/build}"

if [[ $# -gt 1 ]]; then
    echo "ERROR: Unexpected configuration arguments." >&2
    exit 1
fi

if [[ "$BUILD_DIR" != "$PROJECT_ROOT/build" ]]; then

    source "$PROJECT_ROOT/scripts/iso-session-manager.sh"

    catyos_validate_iso_session \
        "$PROJECT_ROOT" "$BUILD_DIR" || exit 1

fi

test ! -L "$BUILD_DIR" || exit 1

test ! -L "$BUILD_DIR/pacman.conf" || exit 1

mkdir -p "$BUILD_DIR"

if [[ ! -s "$REPO_DIR/catyos.db" ]]; then
    echo "ERROR: CatyOS repository database not found."
    exit 1
fi

cp "$PROJECT_ROOT/profile/pacman.conf" \
   "$BUILD_DIR/pacman.conf"

# Apply approved upstream repository snapshot.
source "$PROJECT_ROOT/scripts/snapshot-manager.sh"

SNAPSHOT_SERVER="$(
    catyos_generate_snapshot_mirrorlist \
        "$PROJECT_ROOT/config/repository-snapshot.lock"
)" || exit 1

test -n "$SNAPSHOT_SERVER"

export SNAPSHOT_SERVER

python3 - "$BUILD_DIR/pacman.conf" <<'PYCONFIG'
from pathlib import Path
import os
import re
import sys

path = Path(sys.argv[1])
text = path.read_text()

server = os.environ["SNAPSHOT_SERVER"]

pattern = r"(?m)^[ \t]*Include[ \t]*=[ \t]*/etc/pacman\.d/mirrorlist[ \t]*$"

updated, count = re.subn(
    pattern,
    lambda match: server,
    text
)

if count != 2:
    raise SystemExit("ERROR: Expected exactly two upstream mirror references.")

sections = re.findall(
    r"(?m)^[ \t]*\[([^\]]+)\][ \t]*$",
    updated
)

if sections != ["options", "core", "extra"]:
    raise SystemExit(f"ERROR: Unexpected repository sections: {sections}")

servers = re.findall(
    r"(?m)^[ \t]*Server[ \t]*=.*$",
    updated
)

if servers != [server, server]:
    raise SystemExit("ERROR: Unexpected upstream servers.")

if re.search(r"(?m)^[ \t]*Include[ \t]*=", updated):
    raise SystemExit("ERROR: Unexpected active Include directive.")

path.write_text(updated)

print("ISO upstream snapshot configuration: PASS")
PYCONFIG

unset SNAPSHOT_SERVER


sed -i "/^\[options\]$/a GPGDir = /etc/pacman.d/gnupg/" "$BUILD_DIR/pacman.conf"

cat >> "$BUILD_DIR/pacman.conf" <<CONFIG

# CatyOS custom packages
[catyos]
SigLevel = Required DatabaseOptional
Server = file://$REPO_DIR
CONFIG

echo "CatyOS build configuration generated:"
echo "$BUILD_DIR/pacman.conf"
