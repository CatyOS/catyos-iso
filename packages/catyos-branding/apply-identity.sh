#!/usr/bin/env bash

set -euo pipefail

IDENTITY="/usr/share/catyos/os-release"

if [[ ! -f "$IDENTITY" ]]; then
    echo "ERROR: CatyOS identity file not found." >&2
    exit 1
fi

ln -sfn ../usr/share/catyos/os-release /etc/os-release

echo "CatyOS system identity applied."
