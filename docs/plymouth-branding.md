# CatyOS Boot Splash

## Overview

CatyOS uses Plymouth for graphical boot feedback after
the bootloader and before the desktop environment starts.

The active theme is maintained in:

profile/airootfs/usr/share/plymouth/themes/catyos/

## Artwork

Official CatyOS artwork:

https://github.com/CatyOS/catyos-artworks/blob/main/branding/logos/iso/splashScreen.png

The splash uses the original cat illustration and
CatyOS wordmark on a black background.

## Loading animation

The native Plymouth two-step module is retained.

The loading indicator contains nine progressively
illuminating dots and stationary lowercase loading text.

There are 36 throbber frames representing nine unique
animation states.

The animation indicates ongoing activity, not actual
boot completion percentage.

## Visual review

A fullscreen animated QML prototype was reviewed
and approved before native Plymouth integration.

QML is not required during system boot.

## Compatibility

Existing bootloader configuration, initramfs hooks,
fallback boot options and recovery dialog assets
are preserved.

## Outstanding acceptance tests

Native Plymouth rendering must be verified for:

- Artwork positioning and resolution compatibility.
- Loading indicator alignment.
- Animation playback and timing.
- Password and recovery dialogs.
- Normal startup, shutdown and reboot.

The QML preview does not replace native boot testing.
