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
