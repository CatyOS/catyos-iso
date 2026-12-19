# CatyOS ISO

CatyOS is an Arch Linux-based desktop operating system that brings together KDE Plasma, a curated application set, graphical installation and distribution-specific system tools. Its goal is to offer an integrated desktop experience while retaining the flexibility of Arch Linux.

This repository contains the live ISO profile, system configuration, desktop and installer integration, and ISO build pipeline.

[Website](https://catyos.github.io/CatyOS-website/) · [ISO releases](https://gitlab.com/catyos1/releases/-/releases) · [Packages](https://github.com/CatyOS/catyos-packages) · [Technical handbook](allaboutiso.readme) · [Contributing](CONTRIBUTING.md)

## Features

- **Desktop:** KDE Plasma, Wayland with XWayland compatibility, CatyOS artwork, Singularity SDDM login theme and Plymouth boot splash.
- **System management:** Pacman, CatyOS System Update, signed CatyOS packages and separate testing and stable repository channels.
- **Native applications:** CatyOS Help Center, a lightweight Notepad and CatRunner, an endless runner game.
- **Everyday applications:** Firefox, Dolphin, Kate, Konsole, Ark, Gwenview, Okular, KCalc, Haruna, VLC and LibreOffice.
- **Developer and creator tools:** Git, GitHub CLI, GitHub Desktop for Linux and OBS Studio.
- **Connectivity:** NetworkManager, Bluetooth, KDE Connect, PipeWire and WirePlumber.
- **Installation:** Calamares graphical installer, with Syslinux for legacy BIOS and GRUB for UEFI live boot.
- **Application distribution:** Flatpak alongside native Arch and CatyOS packages.

The full explicit package selection is maintained in [`profile/packages.x86_64`](profile/packages.x86_64). Inclusion in the profile does not imply that every feature has completed runtime validation.

## Download and try CatyOS

Visit the [official ISO releases](https://gitlab.com/catyos1/releases/-/releases) for available images, release notes and checksums. Verify the downloaded image against its published checksum before writing it to a USB drive. Writing an ISO erases the selected drive.

CatyOS is currently under active development. The latest testing ISO has been built; hardware compatibility and installation validation are ongoing. Testing builds are not intended for production use.

## Building CatyOS from Source

CatyOS uses separate containerized environments for custom
package compilation and ISO generation. Pinned container
images, controlled dependency versions and reusable package
caches improve build consistency and reliability.

### Prerequisites

- Linux development host.
- Podman and Git.
- Bash and Python 3.
- Administrative privileges for ISO assembly.
- Internet connection.
- 8 GB RAM or more recommended.
- 40 GB free disk space or more recommended.

Fedora is the primary tested development host. Compatibility
with other Linux distributions remains a development objective.

The hardware recommendations are practical guidelines rather
than formally validated minimum requirements.

### 1. Clone the repositories

Both repositories must be located within the same parent
directory because they share build infrastructure, caches
and repository artifacts.

```bash
mkdir -p catyos-development
cd catyos-development

git clone https://github.com/CatyOS/catyos-packages.git
git clone https://github.com/CatyOS/catyos-iso.git
```

The initial directory structure should look like this:

```text
catyos-development/
├── catyos-packages/
└── catyos-iso/
```

Shared caches, logs, locks and repository directories are
managed by the build infrastructure during initialization
and subsequent operations.

### 2. Initialize the package builder

```bash
cd catyos-packages
./setup.sh
```

The setup process prepares the package compilation environment,
validates the pinned container image, configures the approved
repository snapshot and installs the required build dependencies.

Initial setup may take considerable time depending on network
speed and hardware performance.

Proceed only when the operation summary reports:

```text
Result: SUCCESS
```

### 3. Initialize the ISO builder

```bash
cd ../catyos-iso
./setup.sh
```

The ISO builder uses a separate privileged Podman environment
for filesystem preparation, package installation, bootloader
configuration and ISO assembly.

Separating the two environments prevents ISO assembly
requirements from unnecessarily affecting package compilation.

Ensure initialization completes successfully before proceeding.

### 4. Compile custom packages

```bash
cd ../catyos-packages
./build.sh
```

This builds the registered CatyOS packages and validates
their packaging metadata.

To rebuild an individual package:

```bash
./build.sh catyos-updater
```

Individual package builds allow contributors to modify
specific components without recompiling the complete
package collection.

Successfully compiled packages are stored as candidate
artifacts. Compilation does not automatically modify the
published repository.

Review the operation summary before proceeding to publication.

### 5. Publish the local package repository

```bash
./publish.sh
```

The publication pipeline validates candidate packages,
prepares repository databases, applies the appropriate
signing configuration and creates a consistent repository
generation for ISO assembly.

Compilation and publication are separate operations so
that incomplete or unsuccessful builds do not replace
a valid repository.

Production signing, remote distribution and release channel
activation are separate maintainer operations.

Contributors do not require access to official production
signing keys for the documented local development workflow.

### 6. Generate the ISO

```bash
cd ../catyos-iso
./build.sh
```

The ISO build pipeline prepares the ArchISO profile,
validates the selected repository, assembles the live
filesystem, configures boot components and generates
the bootable image.

Filesystem compression can be particularly resource-intensive.
Limited terminal output during this stage does not necessarily
indicate a stalled build.

Generated images are stored under:

```text
catyos-iso/out/
```

Inspect the generated artifacts:

```bash
ls -lh out/*.iso
```

Generate SHA-256 checksums before transferring or distributing
ISO images:

```bash
sha256sum out/*.iso
```

A successful ISO build does not independently establish
hardware compatibility or installation reliability.

Test generated images in a virtual machine or through a
bootable USB drive before considering them suitable for release.

### 7. Incremental development

From the shared parent directory, rebuild an individual
custom package and regenerate the ISO:

```bash
(
    set -e
    cd catyos-packages
    ./build.sh PACKAGE_NAME
    ./publish.sh
) && (
    cd catyos-iso
    ./build.sh
)
```

Replace `PACKAGE_NAME` with a registered CatyOS package.

For changes limited to the ISO profile, desktop configuration
or installer configuration, ISO regeneration is generally
sufficient when the existing package repository remains valid.

Existing containers and cached dependencies should be reused
where applicable.

Repeatedly recreating build containers or downloading the
complete dependency inventory is generally unnecessary.

## Build Troubleshooting

The following procedures address common problems encountered
during CatyOS development.

### 1. Package download failures

Example errors:

```text
error: failed retrieving file from archive.archlinux.org
Operation too slow. Less than 1 bytes/sec transferred
error: failed to commit transaction (download library error)
```

These errors commonly result from slow archive servers,
unstable internet connections or interrupted downloads.

CatyOS uses pinned Arch Linux Archive snapshots to maintain
controlled dependency versions across development environments.

A download failure does not necessarily indicate a problem
with the CatyOS source code or approved dependency inventory.

From the affected repository, retry initialization:

```bash
./setup.sh --verbose
```

Previously downloaded packages should be reused where applicable.

#### Inspecting the package builder

Inspect the approved Pacman configuration:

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

If an individual package repeatedly fails to download,
use the approved Pacman configuration inside the corresponding
builder.

For the package builder:

```bash
podman exec -it --user root catyos-pkg-builder \
    pacman \
    --config /etc/catyos-pacman.conf \
    --disable-download-timeout \
    -Sw PACKAGE_NAME
```

For the ISO builder:

```bash
sudo podman exec -it --user root catyos-builder \
    pacman \
    --config /etc/catyos-pacman.conf \
    --disable-download-timeout \
    -Sw PACKAGE_NAME
```

Replace `PACKAGE_NAME` with the affected package.

These recovery commands require the corresponding builder
container to be running and its approved Pacman configuration
to be available.

The ISO builder recovery procedure remains a troubleshooting
option pending full validation.

These commands download packages into the cache without
directly installing them. Resume standard initialization
from the affected repository afterward:

```bash
./setup.sh --verbose
```

Disabling the download timeout allows slow transfers to
continue, but completely stalled connections may require
manual interruption.

Do not replace the pinned repository snapshot, clear
valid package caches or disable signature verification
to resolve network-related failures.

### 2. Initialization or package metadata validation fails

Example initialization error:

```text
ERROR: Initialization record mismatch.
```

Interrupted or incomplete setup operations may leave
the builder without a valid initialization record.

The initialization record allows the build system to verify
that the environment satisfies its required configuration
and dependency conditions before compilation.

Resume initialization from the affected repository:

```bash
./setup.sh --verbose
```

Proceed only after initialization completes successfully.

Another possible packaging error is:

```text
ERROR: Package metadata is outdated.
```

This indicates a difference between the package's
`PKGBUILD` and its committed `.SRCINFO` metadata.

Review the metadata differences reported in the build log.

For example, inspect changes to an affected package:

```bash
git diff -- packages/PACKAGE_NAME/PKGBUILD
git diff -- packages/PACKAGE_NAME/.SRCINFO
```

Replace `PACKAGE_NAME` with the actual package name.

Regenerate or correct the metadata using the approved
package build environment so that `.SRCINFO` accurately
reflects the corresponding `PKGBUILD`.

Retry compilation from the package repository:

```bash
./build.sh PACKAGE_NAME
```

Even metadata formatting differences can cause strict
validation to fail.

Do not manually modify initialization records, bypass
dependency validation or disable metadata verification
to force a successful build.

### 3. ISO generation appears stuck

ISO generation includes computationally expensive operations
such as package installation, filesystem assembly, SquashFS
compression and final image creation.

The build may temporarily stop producing visible terminal
output while these operations continue.

Open a separate terminal to monitor the build without
interrupting the existing operation.

Monitor the privileged ISO builder:

```bash
sudo podman stats
```

Inspect active processes:

```bash
ps -eo pid,stat,etime,%cpu,%mem,comm \
    --sort=-%cpu | head -20
```

Check available memory and storage:

```bash
free -h
df -h
```

Monitor system activity:

```bash
vmstat 2
```

From the `catyos-iso` repository, locate recent build logs:

```bash
find ../.catyos-logs -type f -name '*.log' \
    -printf '%T@ %p\n' | sort -nr | head -10
```

Select the relevant ISO build log and monitor it:

```bash
tail -n 50 -f PATH_TO_ISO_BUILD_LOG
```

Replace `PATH_TO_ISO_BUILD_LOG` with the actual log path.

Common process activity:

| Process | Typical responsibility |
| --- | --- |
| `pacman` | Package download or installation |
| `mkarchiso` | ArchISO build coordination |
| `mksquashfs` | Live filesystem compression |
| `xorriso` | Final ISO image assembly |

High CPU activity from `mksquashfs` generally indicates
active filesystem compression, while `xorriso` activity
indicates ISO image assembly.

High memory consumption, swap usage or slow storage may
increase the time required to complete these operations.

Do not terminate the build solely because terminal output
has temporarily stopped. Inspect resource usage, active
processes and build logs first.

If CPU, storage, network and log activity remain inactive
for an extended period, investigate the active build stage
before deciding whether to interrupt the operation.

### Additional build documentation

For detailed architecture, package responsibilities,
dependency management, repository signing, build scripts
and advanced recovery procedures, refer to the
[CatyOS Technical Handbook](allaboutiso.readme).

For development guidelines, refer to
[CONTRIBUTING.md](CONTRIBUTING.md).

Report persistent build failures through the
[GitHub issue tracker](https://github.com/CatyOS/catyos-iso/issues).

Include the following information:

- Host operating system and version.
- Host architecture.
- Podman version.
- Affected builder.
- Failed build stage.
- Complete error message.
- Relevant diagnostic logs.
- Recovery procedures already attempted.

Review logs for credentials, private keys, authentication
tokens and other sensitive information before sharing
them publicly.

## Repository guide

| Path | Purpose |
| --- | --- |
| [`profile/`](profile/) | ArchISO profile, packages, boot and system configuration |
| [`config/`](config/) | Build configuration and lock files |
| [`scripts/`](scripts/) | Build, validation and maintenance utilities |
| [`docs/`](docs/) | Topic-specific technical documentation |
| [`setup.sh`](setup.sh) | Builder initialization |
| [`build.sh`](build.sh) | ISO generation entry point |
| [`allaboutiso.readme`](allaboutiso.readme) | Detailed architecture and developer handbook |

## Contributing and support

Read [CONTRIBUTING.md](CONTRIBUTING.md) before submitting changes. Report issues with the affected component, host or target system details, reproduction steps and relevant sanitized logs. For package-specific changes, use the [package repository](https://github.com/CatyOS/catyos-packages).

## Licensing and upstream projects

CatyOS integrates software from Arch Linux, KDE and other upstream projects. Individual components and artwork retain their applicable licenses and attribution. Package recipes and accompanying license notices document component-specific terms.

<!-- catyos-portable-desktop:start -->

## Portable Desktop Experience

CatyOS provides a KDE Plasma desktop that can run directly
from bootable USB media.

Persistent USB mode is designed to preserve personal files,
application data and desktop settings across restarts without
requiring installation on an internal drive.

The live environment includes essential desktop applications,
adaptive compressed memory management and virtualization support.

Persistent USB functionality is undergoing hardware validation.

See [allaboutiso.readme](allaboutiso.readme) for technical details.

<!-- catyos-portable-desktop:end -->
