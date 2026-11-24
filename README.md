cat <<'EOF' | tee README.md
# CatyOS

An independent Arch Linux-based distribution built by the CatyOS Project.

CatyOS aims to be a clean, KDE-first Arch experience — a live ISO with KDE Plasma on Wayland, sensible defaults, and no unnecessary bloat.

## Project Goals

- Arch Linux base with a reliable, reproducible ArchISO build
- KDE Plasma desktop on Wayland by default
- A live environment that boots straight into a working desktop
- Preconfigured applications (Firefox, Dolphin, Konsole, Kate, Ark)
- Custom branding, theming, and system defaults
- A path to installation via `archinstall` or a graphical installer

## Current Status

**Early development — no bootable ISO has been released yet.**

The live ISO profile is in progress. The package set, live user, SDDM autologin, and KDE Plasma stack are configured, but the first build and hardware testing are still pending.

## Technology Stack

- **Base:** Arch Linux
- **Build:** ArchISO (`mkarchiso`)
- **Desktop:** KDE Plasma (Wayland)
- **Login manager:** SDDM
- **Init:** systemd
- **Package manager:** pacman
- **Networking:** NetworkManager
- **Audio:** PipeWire
- **Bluetooth:** BlueZ

## Supported Platforms

- `x86_64` (BIOS and UEFI)
- Boot modes: syslinux (BIOS), GRUB (UEFI), systemd-boot (UEFI)

> `aarch64` package lists exist in the profile but are not officially supported yet.

## Building from Source

### Requirements

- A Linux host with Podman and Distrobox
- An Arch Linux container with `archiso` and `arch-install-scripts`
- At least 10 GB of free disk space and 4 GB of RAM
- A stable internet connection (the first build downloads several GB of packages)

### Build steps

```bash
# 1. Clone the repository
git clone https://github.com/CatyOS/catyos-iso.git
cd catyos-iso

# 2. Create an Arch container
distrobox create --name arch-catyos \
  --image quay.io/toolbx/arch-toolbox:latest \
  --additional-flags "--privileged"

# 3. Enter the container
distrobox enter arch-catyos

# 4. Install ArchISO
sudo pacman -Syu --noconfirm archiso arch-install-scripts

# 5. Validate packages (dry run, no ISO produced)
sudo mkarchiso -v -D -w work -o out profile/

# 6. Build the ISO
sudo mkarchiso -v -w work -o out profile/

