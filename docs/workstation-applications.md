# CatyOS Workstation Applications

## Native applications

| Application | Package |
|---|---|
| Firefox | firefox |
| Code - OSS | code |
| OBS Studio | obs-studio |
| GitHub Desktop | github-desktop-bin |
| LibreOffice | libreoffice-still |
| VLC Media Player | vlc |
| CatyOS Notepad | catyos-notepad |

GitHub CLI is included as an additional developer utility.

## Web applications

Discord and Spotify are provided as preinstalled desktop
launchers through catyos-desktop-defaults.

- Discord: https://discord.com/app
- Spotify: https://open.spotify.com/

Both launchers open the default browser and require
internet connectivity.

Spotify playback may require browser DRM support.

Generic communication and music icons are used for
the respective application launchers.

This distribution strategy avoids bundling proprietary
client binaries without established redistribution rights.

## Multimedia support

VLC includes essential FFmpeg, PulseAudio, base
and video-output plugins.

## Credential storage

KDE Wallet provides the Secret Service dependency
required by GitHub Desktop.

## Package security

Packages declaring validpgpkeys use isolated
source-verification keyrings.

Source verification keys remain separate from
CatyOS repository signing keys.

The native Spotify packaging recipe is retained for
future development but remains unregistered and excluded
from automatic builds and repository publication.

## Regression testing

- Spotify metadata verification: 8/8 passed.
- Isolated PGP build pipeline: 5/5 passed.
- Desktop defaults source archive integrity: passed.
- Web launcher archive inclusion: passed.
- Package metadata generation: passed.

## Acceptance testing

A fresh ISO must be tested for:

- All nine application launcher entries.
- Startup of all seven native applications.
- Discord and Spotify web launcher functionality.
- Runtime dependency resolution.
- GitHub Desktop credential storage.
- VLC multimedia playback.
- Spotify browser DRM compatibility.
- Application security and stability.
