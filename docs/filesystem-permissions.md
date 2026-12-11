# CatyOS Filesystem Permission Policy

## Background

Inspection of the December 8, 2026 ISO build revealed
incorrect permissions on custom executables and
security-sensitive filesystem objects.

Affected files included the CatyOS installer launcher,
desktop shortcuts, welcome autostart, wallpaper scripts,
mirror selection utilities and /etc/shadow.

## Permission management

ArchISO does not preserve source file modes when copying
custom airootfs files.

Required ownership and permissions must therefore be
explicitly declared in profile/profiledef.sh.

Git executable permissions alone are insufficient.

All tracked custom executables currently have explicit
permission declarations.

## ISO publication protection

The existing scripts/iso-validator.sh validates filesystem
ownership and permissions inside the generated SquashFS.

Permission requirements are derived directly from the
profile's file_permissions array.

Publication must fail when:

- A declared filesystem object is missing.
- Actual permissions differ from declared permissions.
- Actual ownership differs from declared ownership.

The current validator supports exact-path declarations.
Recursive directory declarations require additional handling.

## Regression validation

The following isolated tests passed:

- All 15 corrected ArchISO permission declarations.
- Rejection of the previously generated defective ISO.
- Detection of incorrect installer permissions.
- Detection of incorrect live shortcuts permissions.
- Acceptance of a valid synthetic SquashFS fixture.

## Remaining validation

The precise historical cause of widespread permission loss
has not been conclusively established.

A fresh complete ISO build must pass filesystem validation
before publication.

Live desktop installer execution, administrative access
and permanent installation remain subject to runtime
acceptance testing.

## Root cause and permanent correction

ArchISO 92-1 sources profiledef.sh inside its _read_profile()
function.

Using declare -A file_permissions creates a function-local
associative array, which disappears when the function returns.

CatyOS now uses declare -gA file_permissions to retain the
permission declarations in the global scope.

Regression testing confirmed:

- Original declaration: 15 entries inside, 0 outside.
- Corrected declaration: 15 entries inside and outside.
- Native ArchISO filesystem preparation: 15/15 checks passed.

No upstream ArchISO modifications are required.

Final ISO filesystem validation remains mandatory.
