#!/usr/bin/env python3

"""Validate custom package caches against a trusted repository snapshot."""

import hashlib
import re
import stat
import sys
from pathlib import Path


def digest(path):
    result = hashlib.sha256()

    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            result.update(block)

    return result.hexdigest()


def regular_file(path):
    return stat.S_ISREG(path.lstat().st_mode)


def validate(repository, cache):

    for directory in (repository, cache):
        if directory.is_symlink() or not directory.is_dir():
            raise RuntimeError(f"Unsafe directory: {directory}")

    packages = sorted(repository.glob("*.pkg.tar.zst"))

    if not packages:
        raise RuntimeError("Repository contains no packages.")

    preserved = missing = invalidated = 0
    removals = []

    # Validate all inputs before changing the cache.
    for package in packages:

        name = package.name

        if not re.fullmatch(
            r"[A-Za-z0-9@._+:-]+\.pkg\.tar\.zst", name
        ):
            raise RuntimeError(f"Unsafe package name: {name}")

        signature = repository / (name + ".sig")

        for source in (package, signature):
            if not regular_file(source) or source.stat().st_size == 0:
                raise RuntimeError(f"Invalid repository file: {source}")

        cached = cache / name
        cached_signature = cache / (name + ".sig")

        entries = [
            cached,
            cached_signature,
            cache / (name + ".part"),
            cache / (name + ".sig.part"),
        ]

        for entry in entries:
            if entry.exists() or entry.is_symlink():
                if not regular_file(entry):
                    raise RuntimeError(f"Unsafe cache entry: {entry}")

        if not cached.exists():
            removals.extend(
                entry for entry in entries[1:] if entry.exists()
            )
            missing += 1
            print(f"[MISSING] {name}")
            continue

        if (
            cached_signature.exists()
            and digest(cached) == digest(package)
            and digest(cached_signature) == digest(signature)
        ):
            preserved += 1
            print(f"[PRESERVED] {name}")

        else:
            removals.extend(
                entry for entry in entries if entry.exists()
            )
            invalidated += 1
            print(f"[INVALIDATE] {name}")

    for entry in removals:
        entry.unlink()

    print(f"Preserved packages: {preserved}")
    print(f"Missing packages: {missing}")
    print(f"Invalidated packages: {invalidated}")
    print("Custom package cache validation: PASS")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(
            "Usage: custom-cache-validator.py REPOSITORY CACHE"
        )

    try:
        validate(Path(sys.argv[1]), Path(sys.argv[2]))
    except (OSError, RuntimeError) as error:
        raise SystemExit(f"ERROR: {error}")
