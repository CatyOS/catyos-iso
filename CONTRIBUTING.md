# Contributing to CatyOS ISO

## Repository responsibilities

This repository owns ISO assembly and operating system integration.

Custom package sources belong in catyos-packages.

## Development workflow

    git pull --ff-only
    git switch -c feature/description

Modify the relevant ArchISO profile or integration scripts.

Validate shell scripts:

    bash -n build.sh
    bash -n setup.sh
    bash -n scripts/build-iso.sh
    bash -n scripts/prepare-config.sh

Verify the signed package repository before building.

    ./build.sh

## Testing requirements

Test new ISO images in an isolated virtual machine where possible.

Validate:

- BIOS and UEFI boot
- KDE Plasma desktop startup
- Networking and audio
- Installer startup
- User account configuration
- Installed-system boot
- Package management
- System identity

Never test destructive installation operations on a disk
containing important data.

## Security requirements

Do not commit signing keys, credentials, generated images,
package binaries or temporary build directories.

Do not disable package signature verification.

Privileged build operations must remain limited to trusted code.

Submit descriptive commits and request review before merging
significant architecture changes.
