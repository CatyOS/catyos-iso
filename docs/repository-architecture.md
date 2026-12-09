# CatyOS Authoritative Package Repository

## Architecture

CatyOS ISO generation consumes a specific committed package
repository generation maintained by catyos-packages.

The ISO builder does not require synchronized copies of
the legacy shared and ISO-local repositories.

## Build lifecycle

1. Acquire workspace repository operation locks.
2. Resolve the committed repository generation.
3. Create an isolated repository snapshot.
4. Verify repository inventory and package database integrity.
5. Generate session-specific Pacman configuration.
6. Verify snapshot integrity before ArchISO execution.
7. Generate the ISO using the selected repository snapshot.
8. Verify snapshot integrity after ArchISO execution.
9. Validate and publish the ISO artifact.
10. Generate the build manifest.
11. Remove the temporary repository snapshot.

## Security

Package signature verification remains mandatory.

Snapshot files have ordinary write permissions removed.
This protects against accidental modification but is not
equivalent to a privileged read-only filesystem mount.

Repository integrity verification detects persistent changes
to the snapshot before artifact publication.

## Build provenance

Each ISO build session records its selected generation in:

    build/sessions/<session-id>/repository-generation

Manifest schema version 2 reads the generation from this
session record rather than the current repository pointer.

The manifest also verifies the session artifact identity
and the published ISO checksum.

Other source and environment information remains based on
post-build workspace observation.

## Migration

Legacy repository directories are preserved.

Existing packages, signing keys, builder containers,
repository generations and caches are not deleted.

## Validation

Static validation and isolated regression testing are
performed during implementation.

Complete ISO generation and Fedora/Kubuntu acceptance testing
are deferred until the stabilization changes are integrated.
