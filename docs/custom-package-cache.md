# Custom Package Cache Invalidation

## Problem

Rebuilding a custom package without changing its version
can produce different package contents under the same
filename.

Previously cached archives may consequently fail signature
verification against a newly published repository.

## Solution

Validate both persistent host and container package caches
against the selected authoritative repository snapshot.

The validator compares SHA256 checksums for package archives
and detached signatures.

Matching entries are preserved. Mismatched custom archives
and their associated signatures and partial downloads are
invalidated.

Missing archives are retrieved normally by Pacman.

## Security guarantees

- Mandatory PGP verification remains enabled.
- Official Arch package caches are preserved.
- Repository signing keys remain unchanged.
- Published repository generations remain unchanged.
- Unexpected symbolic links are rejected.
- Missing repository signatures cause validation failure.
- Existing cache collision checks remain enforced.

## Execution order

1. Acquire the repository lock.
2. Select the authoritative repository generation.
3. Prepare the immutable build snapshot.
4. Validate the persistent host package cache.
5. Validate the container package cache.
6. Generate the ISO using normal Pacman verification.
7. Preserve the updated package cache.

## Regression testing

Isolated tests cover matching packages, stale packages,
mismatched signatures, orphan signatures, partial downloads,
official package preservation and unsafe inputs.

Actual ISO generation remains the final integration test.
