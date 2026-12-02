#!/usr/bin/env python3

"""Generate and compare CatyOS package cache inventories."""

import hashlib
import json
import os
import re
import stat
import sys
from pathlib import Path


PATTERN = re.compile(
    r"[A-Za-z0-9@._+:-]+\.pkg\.tar\.(zst|xz)(\.sig)?"
)

SHA256 = re.compile(r"[a-f0-9]{64}")


def require(condition, message):

    if not condition:
        raise SystemExit(f"ERROR: {message}")


def inventory(directory):

    require(
        directory.is_dir() and not directory.is_symlink(),
        f"Invalid cache directory: {directory}"
    )

    result = {}

    for path in sorted(directory.iterdir()):

        if not PATTERN.fullmatch(path.name):
            continue

        descriptor = os.open(
            path,
            os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
        )

        with os.fdopen(descriptor, "rb") as stream:

            before = os.fstat(stream.fileno())

            require(
                stat.S_ISREG(before.st_mode)
                and before.st_size > 0,
                f"Invalid cached archive: {path}"
            )

            checksum = hashlib.sha256()

            for block in iter(
                lambda: stream.read(1024 * 1024), b""
            ):
                checksum.update(block)

            after = os.fstat(stream.fileno())

            require(
                before.st_size == after.st_size
                and before.st_mtime_ns == after.st_mtime_ns
                and before.st_ctime_ns == after.st_ctime_ns,
                f"Cache archive changed during inspection: {path}"
            )

            result[path.name] = {
                "size": before.st_size,
                "sha256": checksum.hexdigest()
            }

    return result


def load_inventory(path):

    data = json.loads(path.read_text())

    require(
        isinstance(data, dict),
        "Invalid inventory format."
    )

    for name, entry in data.items():

        require(
            PATTERN.fullmatch(name),
            f"Invalid archive name: {name}"
        )

        require(
            isinstance(entry, dict)
            and set(entry) == {"size", "sha256"}
            and type(entry["size"]) is int
            and entry["size"] > 0
            and isinstance(entry["sha256"], str)
            and SHA256.fullmatch(entry["sha256"]),
            f"Invalid inventory entry: {name}"
        )

    return data


def compare(source, destination):

    missing = []
    identical = []
    conflicting = []

    for name, entry in sorted(source.items()):

        if name not in destination:
            missing.append(name)

        elif entry == destination[name]:
            identical.append(name)

        else:
            conflicting.append(name)

    return {
        "missing": missing,
        "identical": identical,
        "conflicting": conflicting
    }


if __name__ == "__main__":

    require(
        len(sys.argv) >= 2,
        "Action required."
    )

    action = sys.argv[1]

    if action == "inventory":

        require(len(sys.argv) == 3, "Invalid arguments.")

        result = inventory(Path(sys.argv[2]))

    elif action == "compare":

        require(len(sys.argv) == 4, "Invalid arguments.")

        result = compare(
            load_inventory(Path(sys.argv[2])),
            load_inventory(Path(sys.argv[3]))
        )

    else:

        raise SystemExit(f"ERROR: Unsupported action: {action}")

    print(json.dumps(result, sort_keys=True, indent=2))
