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

## Build from source

The build system separates custom package compilation from ISO assembly using Podman and ArchISO. Pinned container images, approved dependency snapshots, package validation and transactional repository publication help keep build inputs consistent.

A Linux host with Git, Podman, Bash, Python 3, adequate storage and memory, internet access and administrative access for ISO assembly is required. Fedora is the tested development host; Kubuntu compatibility remains a development target.

Clone the repositories into the same workspace:

```bash
git clone https://github.com/CatyOS/catyos-packages.git
git clone https://github.com/CatyOS/catyos-iso.git
git clone https://github.com/CatyOS/catyos-mirrorlist.git
```

Initialize the builders, compile packages, publish a local repository and generate the ISO:

```bash
(cd catyos-packages && ./setup.sh)
(cd catyos-iso && ./setup.sh)
(cd catyos-packages && ./build.sh && ./publish.sh)
(cd catyos-iso && ./build.sh)
```

Generated images are stored in `catyos-iso/out/`. Production publication is a separate maintainer operation. See the technical handbook for build architecture, trust configuration and recovery procedures.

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
