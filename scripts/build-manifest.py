#!/usr/bin/env python3

import datetime
import hashlib
import json
import os
import platform
import re
import subprocess
import sys
import tempfile
from pathlib import Path


def digest(path):
    checksum = hashlib.sha256()

    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1048576), b""):
            checksum.update(block)

    return checksum.hexdigest()


def command(*args):
    return subprocess.check_output(
        args, text=True
    ).strip()


def git_state(project):
    return {
        "commit": command(
            "git", "-C", str(project), "rev-parse", "HEAD"
        ),
        "dirty": bool(command(
            "git", "-C", str(project),
            "status", "--porcelain"
        ))
    }


def environment(project):
    result = {}

    for name in (
        "container-image.lock",
        "repository-snapshot.lock",
        "dependencies.lock",
        "installation-reasons.lock"
    ):
        path = project / "config" / name

        if not path.is_file():
            raise SystemExit(f"Missing environment lock: {path}")

        result[name] = {
            "sha256": digest(path)
        }

        if name in (
            "container-image.lock",
            "repository-snapshot.lock"
        ):
            result[name]["value"] = path.read_text().strip()

    return result


workspace = Path(sys.argv[1]).resolve()
artifact = Path(sys.argv[2]).resolve()

iso_project = workspace / "catyos-iso"
package_project = workspace / "catyos-packages"

if artifact.parent != iso_project / "out":
    raise SystemExit("Invalid ISO output location.")

if not artifact.is_file() or artifact.stat().st_size == 0:
    raise SystemExit("Invalid ISO artifact.")

session = re.search(
    r"(\d{8}T\d{6}Z-[A-Za-z0-9]{8})\.iso$",
    artifact.name
)

if not session:
    raise SystemExit("Invalid ISO session identifier.")

session_id = session.group(1)

# Read protected session metadata inside the rootful ISO builder.
session_reader = r"""
import json
import re
import sys
from pathlib import Path

session_id = sys.argv[1]

if not re.fullmatch(r"[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}", session_id):
    raise SystemExit("Invalid session identifier.")

directory = Path("/workspace/build/sessions") / session_id

for parent in (
    Path("/workspace/build"),
    Path("/workspace/build/sessions"),
    directory,
):
    if not parent.is_dir() or parent.is_symlink():
        raise SystemExit("Invalid ISO build session directory.")

records = {}

for name in (
    "session.state",
    "repository-generation",
    "published-artifact",
):
    record = directory / name

    if not record.is_file() or record.is_symlink():
        raise SystemExit(f"Missing or invalid session record: {name}")

    records[name] = record.read_text().strip()

print(json.dumps(records))
"""

records = json.loads(command(
    "sudo", "podman", "exec",
    "catyos-builder", "python3", "-c",
    session_reader, session_id
))

if records["session.state"] != "COMPLETED":
    raise SystemExit("ISO session is not completed.")

generation = records["repository-generation"]

if not re.fullmatch(r"sha256-[a-f0-9]{64}", generation):
    raise SystemExit("Invalid session repository generation.")

generation_directory = (
    workspace / ".catyos-repository/generations" / generation
)

if not generation_directory.is_dir() or generation_directory.is_symlink():
    raise SystemExit("Recorded repository generation is unavailable.")

if records["published-artifact"] != artifact.name:
    raise SystemExit("Session artifact identity mismatch.")

checksum = digest(artifact)

expected = (
    f"{checksum}  {artifact.name}\n"
)

if Path(str(artifact) + ".sha256").read_text() != expected:
    raise SystemExit("ISO checksum verification failed.")

manifest = {
    "schema_version": 2,
    "distribution": "CatyOS",
    "session": session_id,
    "recorded_at_utc": datetime.datetime.now(
        datetime.timezone.utc
    ).isoformat(),
    "architecture": "x86_64",
    "artifact": {
        "filename": artifact.name,
        "size_bytes": artifact.stat().st_size,
        "sha256": checksum
    },
    "host": {
        "system": platform.system(),
        "machine": platform.machine()
    },
    "archiso": command(
        "sudo", "podman", "exec",
        "catyos-builder", "pacman", "-Q", "archiso"
    ),
    "sources": {
        "iso": git_state(iso_project),
        "packages": git_state(package_project)
    },
    "environment": {
        "iso": environment(iso_project),
        "packages": environment(package_project)
    },
    "repository_generation": generation,
    "repository_provenance": "build-session repository generation",
    "provenance": "post-build workspace observation"
}

destination = Path(str(artifact) + ".manifest.json")

with tempfile.TemporaryDirectory(
    prefix=".manifest-", dir=artifact.parent
) as temporary:

    staged = Path(temporary) / "manifest.json"

    staged.write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n"
    )

    os.link(staged, destination)

print(f"Build manifest generated: {destination}")
