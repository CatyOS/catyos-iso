# CatyOS Fastfetch Artwork

Repository: https://github.com/CatyOS/catyos-artworks

Upstream revision: c4e0dfb18aae203db0fbf80029ae941c7eff6c0b

The upstream ASCII artwork is bundled into the ISO
profile with the original geometry preserved.

Local adaptations:
- Magenta outer paw pads.
- Cyan central paw pad.
- System-wide absolute logo path.
- System and default user configuration.

Assets are vendored for reproducible offline builds.

## Terminal integration

- JetBrains Mono Nerd Font.
- Dedicated CatyOS Konsole profile.
- Automatic Fastfetch startup in interactive Bash.
- Dynamic OS identification using CatyOS branding metadata.

## Completed isolated testing

- Fastfetch 2.71.0-1.
- Two-tone ASCII paw rendering.
- CatyOS OS metadata detection.
- Fresh user configuration inheritance.
- Bash and Zsh syntax validation.

## Pending actual CatyOS acceptance testing

- Boot the freshly generated CatyOS ISO.
- Open Konsole and verify automatic Fastfetch execution.
- Verify magenta and cyan paw logo rendering.
- Verify Nerd Font icons without missing glyphs.
- Verify actual CatyOS kernel and desktop information.
- Verify manual Fastfetch execution.
- Verify configuration inheritance after installation.
- Verify non-interactive shells remain unaffected.

Container validation does not constitute live ISO acceptance.

## Zsh compatibility

The official grml-zsh-config package owns /etc/skel/.zshrc.
CatyOS preserves that file to prevent Pacman file conflicts.

Manual Fastfetch execution remains supported in Zsh.
Automatic Zsh startup integration is deferred.
