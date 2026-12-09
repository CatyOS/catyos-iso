# CatyOS Live Package Management

## Repository Databases

ArchISO intentionally removes Pacman synchronization
databases during live filesystem cleanup.

Missing synchronization databases on a freshly booted
live ISO are therefore expected.

The installed package database remains available.

## Package Management

Use:

    pacman -Q

To list installed packages.

For a supported full-system repository synchronization
and upgrade, use:

    sudo pacman -Syu

Avoid unsupported partial upgrades.

Full-system upgrades inside a temporary live environment
may consume significant memory and storage.

## Architecture

CatyOS retains native ArchISO database cleanup behaviour.

Existing mirror configuration, Pacman keyring initialization
and upstream package management mechanisms are preserved.

No custom database restoration service is required.

Runtime verification remains part of consolidated ISO testing.
