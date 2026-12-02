#!/usr/bin/env bash

# CatyOS standardized build cache management.

catyos_initialize_cache_workspace() (
    set -euo pipefail

    local workspace="${1:?Workspace required}"
    local cache="$workspace/.catyos-cache"
    local directory

    umask 077

    test -d "$workspace" || exit 1

    for directory in \
        "$cache" \
        "$cache/pacman" \
        "$cache/pacman/package-builder" \
        "$cache/pacman/iso-builder" \
        "$cache/sources" \
        "$cache/compiler" \
        "$cache/metadata"
    do

        if [[ -L "$directory" ]]; then
            echo "ERROR: Unexpected cache symbolic link: $directory" >&2
            exit 1
        fi

        mkdir -p -- "$directory" || exit 1

        test -d "$directory" || exit 1
        test -w "$directory" || exit 1
        test -O "$directory" || exit 1

    done

    echo "Cache workspace initialization: PASS"
)

catyos_get_cache_directory() (
    set -euo pipefail

    local workspace="${1:?Workspace required}"
    local category="${2:?Cache category required}"
    local directory

    case "$category" in

        package-builder)
            directory="$workspace/.catyos-cache/pacman/package-builder"
            ;;

        iso-builder)
            directory="$workspace/.catyos-cache/pacman/iso-builder"
            ;;

        sources)
            directory="$workspace/.catyos-cache/sources"
            ;;

        compiler)
            directory="$workspace/.catyos-cache/compiler"
            ;;

        metadata)
            directory="$workspace/.catyos-cache/metadata"
            ;;

        *)
            echo "ERROR: Unsupported cache category: $category" >&2
            exit 1
            ;;

    esac

    catyos_initialize_cache_workspace "$workspace" \
        >&2 || exit 1

    printf '%s\n' "$directory"
)

catyos_report_cache_usage() (
    set -euo pipefail

    local workspace="${1:?Workspace required}"
    local cache="$workspace/.catyos-cache"

    test -d "$cache" || exit 1
    test ! -L "$cache" || exit 1

    echo "===== CATYOS CACHE USAGE ====="

    du -sh \
        "$cache/pacman/package-builder" \
        "$cache/pacman/iso-builder" \
        "$cache/sources" \
        "$cache/compiler" \
        "$cache/metadata" || exit 1

    echo "----- Total cache storage -----"

    du -sh "$cache" || exit 1
)


# Persistent Pacman archive caching.

catyos_export_pacman_cache() (
    set -euo pipefail

    local container="${1:?Container required}"
    local workspace="${2:?Workspace required}"
    local category="${3:?Cache category required}"

    shift 3

    local -a runtime=("$@")
    local destination temporary

    case "$category" in
        package-builder|iso-builder)
            ;;
        *)
            echo "ERROR: Invalid Pacman cache category." >&2
            exit 1
            ;;
    esac

    destination="$(
        catyos_get_cache_directory "$workspace" "$category"
    )" || exit 1

    temporary="$(mktemp -d "$destination/.export.XXXXXX")" \
        || exit 1

    trap 'rm -rf -- "$temporary"' EXIT

    "${runtime[@]}" exec --user 0 "$container" \
        bash -ec '
            set -o pipefail

            cd /var/cache/pacman/pkg

            find . -maxdepth 1 -type f \
                \( -name "*.pkg.tar.zst" \
                -o -name "*.pkg.tar.xz" \
                -o -name "*.pkg.tar.zst.sig" \
                -o -name "*.pkg.tar.xz.sig" \) \
                -print0 |
                tar --null --files-from=- -cf -
        ' > "$temporary/cache.tar" || exit 1

    python3 - "$temporary" "$destination" <<'PYTHON' || exit 1
from pathlib import Path
import hashlib
import os
import re
import shutil
import sys
import tarfile

temporary = Path(sys.argv[1])
destination = Path(sys.argv[2])

pattern = re.compile(
    r"[A-Za-z0-9@._+:-]+\.pkg\.tar\.(zst|xz)(\.sig)?"
)

def digest(path):
    result = hashlib.sha256()

    with path.open("rb") as stream:
        for block in iter(
            lambda: stream.read(1024 * 1024), b""
        ):
            result.update(block)

    return result.hexdigest()

seen = set()
added = 0
reused = 0

with tarfile.open(temporary / "cache.tar", "r:") as archive:

    for member in archive:

        name = member.name.removeprefix("./")

        if (
            not member.isfile()
            or not pattern.fullmatch(name)
            or name in seen
            or member.size <= 0
        ):
            raise SystemExit(
                f"ERROR: Invalid cache archive entry: {name}"
            )

        seen.add(name)

        staged = temporary / name
        target = destination / name

        source = archive.extractfile(member)

        if source is None:
            raise SystemExit(
                f"ERROR: Unreadable archive: {name}"
            )

        with source, staged.open("xb") as output:
            shutil.copyfileobj(source, output)

        if staged.stat().st_size != member.size:
            raise SystemExit(
                f"ERROR: Archive size mismatch: {name}"
            )

        if os.path.lexists(target):

            if target.is_symlink() or not target.is_file():
                raise SystemExit(
                    f"ERROR: Invalid cache destination: {name}"
                )

            if digest(staged) != digest(target):
                raise SystemExit(
                    f"ERROR: Cache filename collision: {name}"
                )

            reused += 1

        else:

            staged.chmod(0o600)
            staged.rename(target)

            added += 1

print(f"New cache entries: {added}")
print(f"Existing cache entries reused: {reused}")
print(f"Total exported entries: {len(seen)}")
PYTHON

    echo "Pacman cache export: PASS ($category)"
)


# Controlled Pacman cache import.

catyos_import_pacman_cache() (
    set -euo pipefail

    local container="${1:?Container required}"
    local workspace="${2:?Workspace required}"
    local category="${3:?Cache category required}"

    shift 3

    local -a runtime=("$@")
    local source

    case "$category" in
        package-builder|iso-builder)
            ;;
        *)
            echo "ERROR: Invalid cache category." >&2
            exit 1
            ;;
    esac

    source="$(
        catyos_get_cache_directory "$workspace" "$category"
    )" || exit 1

    python3 - "$source" <<'PYTHON' | \
        "${runtime[@]}" exec -i --user 0 "$container" \
        bash -ec '

            set -o pipefail

            cache="/var/cache/pacman/pkg"

            test -d "$cache"
            test ! -L "$cache"

            staging="$(mktemp -d "$cache/.import.XXXXXX")"

            trap '\''rm -rf -- "$staging"'\'' EXIT

            tar --no-same-owner \
                --no-same-permissions \
                -xf - -C "$staging"

            shopt -s nullglob dotglob

            added=0
            reused=0

            # Validate all collisions before modifying cache.

            for file in "$staging"/*; do

                test -f "$file"
                test ! -L "$file"
                test -s "$file"

                name="${file##*/}"
                destination="$cache/$name"

                test ! -L "$destination"

                if [[ -e "$destination" ]]; then

                    test -f "$destination"

                    if ! cmp -s "$file" "$destination"; then
                        echo "ERROR: Cache collision: $name" >&2
                        exit 1
                    fi
                fi

            done

            # Import missing archives.

            for file in "$staging"/*; do

                destination="$cache/${file##*/}"

                if [[ -e "$destination" ]]; then

                    reused=$((reused + 1))

                else

                    chmod 644 "$file"

                    mv -- "$file" "$destination"

                    added=$((added + 1))

                fi

            done

            echo "Imported cache entries: $added"
            echo "Reused cache entries: $reused"

        ' || exit 1
from pathlib import Path
import os
import re
import stat
import sys
import tarfile

root = Path(sys.argv[1])

pattern = re.compile(
    r"[A-Za-z0-9@._+:-]+\.pkg\.tar\.(zst|xz)(\.sig)?"
)

with tarfile.open(
    fileobj=sys.stdout.buffer,
    mode="w|"
) as archive:

    for path in sorted(root.iterdir()):

        if not pattern.fullmatch(path.name):
            continue

        descriptor = os.open(
            path,
            os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
        )

        with os.fdopen(descriptor, "rb") as stream:

            info = os.fstat(stream.fileno())

            if (
                not stat.S_ISREG(info.st_mode)
                or info.st_size <= 0
            ):
                raise SystemExit(
                    f"ERROR: Invalid cached archive: {path}"
                )

            member = tarfile.TarInfo(path.name)

            member.size = info.st_size
            member.mode = 0o644

            archive.addfile(member, stream)

PYTHON

    echo "Pacman cache import: PASS ($category)"
)
