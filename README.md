# CatyOS ISO

CatyOS is an Arch Linux-based operating system currently under
active development.

This repository contains the live ISO profile, system configuration,
desktop integration, installer configuration and ISO build pipeline.

## Current architecture

- Arch Linux x86_64
- ArchISO
- KDE Plasma
- Wayland
- SDDM
- PipeWire and WirePlumber
- Calamares installer
- Syslinux BIOS boot
- systemd-boot UEFI boot

## Build requirements

- Linux development host
- Podman
- Git
- Sufficient disk space and memory
- Internet connection
- Administrative access for ISO assembly

Fedora is the tested development host.
Kubuntu compatibility is a development target.

## Quick start

Clone both repositories into the same parent directory:

    git clone https://github.com/CatyOS/catyos-packages.git
    git clone https://github.com/CatyOS/catyos-iso.git

Set up the package builder:

    cd catyos-packages
    ./setup.sh

Set up the ISO builder:

    cd ../catyos-iso
    ./setup.sh

Compile and publish packages:

    cd ../catyos-packages
    ./build.sh
    ./publish.sh

Generate the ISO:

    cd ../catyos-iso
    ./build.sh

Generated ISO images are stored in out/.

## Troubleshooting

### Package download failures during builder initialization

CatyOS uses a pinned Arch Linux Archive repository snapshot to maintain consistent dependency versions across development environments.

During builder initialization, Pacman may encounter download failures due to unstable internet connections, slow archive servers or temporary network interruptions.

Common error messages include:

```text
error: failed retrieving file from archive.archlinux.org
Operation too slow. Less than 1 bytes/sec transferred the last 10 seconds
error: failed to commit transaction (download library error)
Errors occurred, no packages were upgraded.
```

These errors indicate a failed package download transaction and do not necessarily indicate a problem with the CatyOS source code, dependency inventory or container infrastructure.

### Understanding package version verification

During initialization, the build system may display messages such as:

```text
Validated base package versions: 214
Base-image version compatibility: PASS
Exact repository versions verified: 300
Exact transaction inventory: PASS
```

These messages indicate that the build system has validated the required package versions against the approved repository snapshot.

They do not indicate that all packages have already been downloaded or installed.

The number of verified packages may change as the approved dependency inventory evolves.

### Recovering from an interrupted download

Ensure that your internet connection is stable.

From the `catyos-packages` repository, retry initialization:

```bash
./setup.sh --verbose
```

The existing builder and cached packages should be reused where applicable.

Successfully downloaded packages do not normally need to be downloaded again.

### Resolving repeated download timeouts

CatyOS uses a custom Pacman configuration inside its build containers:

```text
/etc/catyos-pacman.conf
```

Modifying the default `/etc/pacman.conf` does not resolve timeout issues for operations using the CatyOS-specific configuration.

Inspect the approved configuration:

```bash
podman exec --user root catyos-pkg-builder \
    cat /etc/catyos-pacman.conf
```

Inspect the existing package cache:

```bash
podman exec --user root catyos-pkg-builder \
    du -sh /var/cache/pacman/pkg
```

Identify incomplete downloads:

```bash
podman exec --user root catyos-pkg-builder \
    find /var/cache/pacman/pkg -name '*.part'
```

Download an individual failed package with the default download timeout disabled:

```bash
podman exec -it --user root catyos-pkg-builder \
    pacman \
    --config /etc/catyos-pacman.conf \
    --disable-download-timeout \
    -Sw PACKAGE_NAME
```

Replace `PACKAGE_NAME` with the package reported in the error.

For example:

```bash
podman exec -it --user root catyos-pkg-builder \
    pacman \
    --config /etc/catyos-pacman.conf \
    --disable-download-timeout \
    -Sw liburing
```

This downloads packages into the cache without installing them.

### Downloading the complete dependency inventory

If multiple packages repeatedly fail, download the complete dependency inventory before retrying initialization.

The following recovery procedure requires Bash and Python 3 on the development host.

Run it from the `catyos-packages` repository:

```bash
(
    set -euo pipefail

    LOG_DIR="../.catyos-logs/packages"

    mapfile -t PACKAGES < <(
        python3 - "$LOG_DIR" <<'PYTHON'
import re
import sys
from pathlib import Path

directory = Path(sys.argv[1])

logs = sorted(
    directory.glob("setup-*.log"),
    key=lambda path: path.stat().st_mtime,
    reverse=True
)

for log in logs:
    for line in log.read_text(errors="replace").splitlines():
        match = re.match(
            r"^\s*Packages \((\d+)\)\s+(.+)$",
            line
        )

        if not match:
            continue

        expected = int(match.group(1))
        entries = match.group(2).split()

        if len(entries) != expected:
            continue

        print(f"Using setup log: {log}", file=sys.stderr)

        for entry in entries:
            print(entry.rsplit("-", 2)[0])

        sys.exit(0)

sys.exit("ERROR: Valid package inventory not found.")
PYTHON
    )

    if [[ "${#PACKAGES[@]}" -eq 0 ]]; then
        echo "ERROR: Package inventory could not be extracted."
        exit 1
    fi

    echo "Package targets: ${#PACKAGES[@]}"

    podman exec -it --user root catyos-pkg-builder \
        pacman \
        --config /etc/catyos-pacman.conf \
        --disable-download-timeout \
        -Sw "${PACKAGES[@]}"

    echo "===== RESUME BUILDER INITIALIZATION ====="

    ./setup.sh --verbose
)
```

Review the selected setup log and ensure it belongs to the current approved dependency snapshot before proceeding with the download.

This procedure:

- Extracts package targets from a recorded setup transaction.
- Uses the existing pinned repository configuration.
- Reuses previously downloaded packages.
- Disables the default download timeout for the recovery operation.
- Downloads dependencies without directly installing them.
- Resumes the standard initialization process.

The standard setup script remains responsible for validating exact package versions, transaction inventory and initialization records.

Disabling the download timeout may cause a completely stalled connection to remain active for an extended period. Interrupt the operation if the connection becomes unresponsive.

### Initialization record mismatch

Attempting to compile packages after interrupted or unsuccessful initialization may produce:

```text
[STAGE] Builder initialization verification
ERROR: Initialization record mismatch.
```

This indicates that the builder has not satisfied the required initialization verification.

Resume initialization from the corresponding repository:

```bash
./setup.sh --verbose
```

Ensure that the operation completes successfully:

```text
Operation Summary
Result: SUCCESS
```

Only proceed with compilation after successful initialization.

If the mismatch persists, report the issue rather than manually modifying initialization records.

### ISO builder download failures

The ISO builder uses a separate privileged Podman container.

Inspect its configuration and cache:

```bash
sudo podman exec --user root catyos-builder \
    cat /etc/catyos-pacman.conf

sudo podman exec --user root catyos-builder \
    du -sh /var/cache/pacman/pkg
```

If the approved configuration is present, download an individual failed package using:

```bash
sudo podman exec -it --user root catyos-builder \
    pacman \
    --config /etc/catyos-pacman.conf \
    --disable-download-timeout \
    -Sw PACKAGE_NAME
```

Replace `PACKAGE_NAME` with the package reported in the error.

Resume initialization from the `catyos-iso` repository:

```bash
./setup.sh --verbose
```

The equivalent ISO builder recovery procedure should be treated as a troubleshooting option pending full validation.

### Package reinstallation warnings

Pacman may report warnings such as:

```text
warning: gcc is up to date -- reinstalling
warning: python is up to date -- reinstalling
warning: zlib is up to date -- reinstalling
```

These warnings can occur when reconstructing the approved dependency inventory.

They are not necessarily fatal errors. Inspect the final operation summary to determine whether initialization succeeded.

### Important recovery precautions

Do not attempt to resolve download failures by:

- Deleting existing builder containers unnecessarily.
- Clearing the Pacman package cache.
- Replacing the pinned snapshot with rolling-release mirrors.
- Disabling package signature verification.
- Manually modifying initialization records.
- Bypassing dependency version or transaction validation.
- Running Arch Linux package management commands directly on the development host.

These actions may compromise reproducibility, package integrity or builder consistency.

### Reporting persistent build failures

Collect the following information before opening a GitHub issue:

- Host operating system and version.
- Podman version.
- Host architecture.
- Builder container name.
- Failed initialization stage.
- Complete error message.
- Relevant setup log.
- Whether the documented recovery procedure was attempted.

Build logs are maintained under the shared `.catyos-logs/` directory.

Use verbose mode for detailed initialization diagnostics:

```bash
./setup.sh --verbose
```

For compilation-related failures:

```bash
./build.sh --verbose
```

Review logs for credentials, authentication tokens, private keys and other sensitive information before sharing them publicly.

## Development workflow

Package sources are maintained independently in catyos-packages.

After modifying a custom package, rebuild and publish it before
generating a new ISO.

For ISO-only changes, package recompilation is generally unnecessary
when the existing signed repository remains valid.

## Development status

The initial CatyOS live ISO has successfully booted on physical hardware.

The separated package compilation and publication pipeline has been tested.

A complete ISO rebuild using the separated repositories and a full
installation test remain pending.

CatyOS is not currently a production-ready operating system.

## Technical documentation

See allaboutiso.readme for architecture and build details.

## Related repository

https://github.com/CatyOS/catyos-packages
