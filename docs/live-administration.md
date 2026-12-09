# CatyOS Live Administration

## Purpose

The CatyOS live environment provides administrative access
for hardware testing, troubleshooting and installation.

The installed operating system retains normal password-based
administrative authentication.

## Live environment

- Detect the ArchISO boot mountpoint.
- Resolve the SDDM automatic-login account.
- Validate the live account identity.
- Generate a volatile sudoers policy under /run.
- Assign the live account to the wheel group.
- Validate sudoers configuration using visudo.
- Complete administration setup before the display manager.

## Security boundaries

Passwordless administrative permissions are generated at runtime.

The persistent ISO filesystem does not contain an active
NOPASSWD authorization rule.

Calamares removes live-only administrative components
from the installed filesystem.

The installed system security stage checks:

- Root account remains locked.
- Live user account is absent.
- Live user shadow entry is absent.
- Live user is absent from the wheel group.
- Live administration components are absent.
- Live autologin configuration is absent.
- Installed sudoers configuration is valid.

## Deferred acceptance testing

Live ISO:

    id
    groups
    sudo -n true
    sudo -n whoami
    sudo visudo -c
    systemctl status catyos-live-admin.service

Expected:

- Live account belongs to wheel.
- Passwordless sudo succeeds.
- Administrative service completes successfully.

Installed system, using the configured administrator:

    sudo -k
    sudo -n true
    sudo -v
    sudo visudo -c
    getent passwd live
    getent group wheel
    sudo passwd -S root

Expected:

- Passwordless sudo is rejected.
- Password-based sudo succeeds.
- Live account is absent.
- Root account is locked.
- Live-only administrative components are absent.

Full boot and installation acceptance testing is deferred
until the consolidated stabilization build.
