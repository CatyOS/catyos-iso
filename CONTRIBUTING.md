# Contributing to CatyOS

Thank you for your interest in contributing to CatyOS.

CatyOS is an independently developed, Arch Linux-based
operating system featuring KDE Plasma, native desktop
applications and a controlled, containerized build system.

We welcome contributions from developers, Linux enthusiasts,
designers, technical writers, testers and anyone interested
in improving the project.

Contributions are not limited to writing code. Testing,
documentation, bug reporting, accessibility improvements
and constructive technical feedback are equally valuable.

## Table of Contents

- [Project Principles](#project-principles)
- [Project Repositories](#project-repositories)
- [Ways to Contribute](#ways-to-contribute)
- [Getting Started](#getting-started)
- [Development Workflow](#development-workflow)
- [Engineering Standards](#engineering-standards)
- [Commit Conventions](#commit-conventions)
- [Testing Requirements](#testing-requirements)
- [Submitting Pull Requests](#submitting-pull-requests)
- [Reporting Bugs](#reporting-bugs)
- [Proposing Features](#proposing-features)
- [Security](#security)
- [Documentation Standards](#documentation-standards)
- [Artwork and Licensing](#artwork-and-licensing)
- [Community Expectations](#community-expectations)

## Project Principles

CatyOS development is guided by the following principles:

- Reliability before unnecessary complexity.
- Maintainable and modular system architecture.
- Controlled and verifiable build environments.
- Security-conscious package and repository management.
- Transparent technical documentation.
- Respect for upstream projects and open-source licenses.
- Evidence-based testing and technical decisions.

Changes should solve a clearly defined problem while
preserving the reliability of existing functionality.

## Project Repositories

CatyOS is organized into multiple repositories, each
with a distinct responsibility.

| Repository | Responsibility |
| --- | --- |
| [catyos-iso](https://github.com/CatyOS/catyos-iso) | Live ISO profile, system integration, installer configuration and ISO build pipeline. |
| [CatyOS-website](https://github.com/CatyOS/CatyOS-website) | Official CatyOS website and public project information. |
| [catyos-artworks](https://github.com/CatyOS/catyos-artworks) | Project artwork, visual identity and branding assets. |
| [catyos-mirrorlist](https://github.com/CatyOS/catyos-mirrorlist) | Package repository mirrorlists and release channel configuration. |
| [catyos-help-center](https://github.com/CatyOS/catyos-help-center) | Native system assistance, diagnostics and troubleshooting. |
| [catyos-notepad](https://github.com/CatyOS/catyos-notepad) | Lightweight native text editor. |
| [catyos-catRunner](https://github.com/CatyOS/catyos-catRunner) | Official CatyOS endless runner game. |
| [.github](https://github.com/CatyOS/.github) | Organization-level documentation and GitHub community configuration. |
| [catyos-focus](https://github.com/CatyOS/catyos-focus) | See the repository README for its scope. |
| [CONTRIBUTING.md](https://github.com/CatyOS/CONTRIBUTING.md) | See the repository README for its scope. |

### Release Distribution

Official ISO release artifacts are distributed through GitLab:

- [CatyOS Releases](https://gitlab.com/catyos1/releases)
- [Available Releases](https://gitlab.com/catyos1/releases/-/releases)

GitHub is the primary platform for source code, development,
issue tracking and contribution management.

GitLab is used for ISO and package distribution.

Before opening an issue or submitting a contribution,
identify the repository responsible for the affected component.

For the complete public repository inventory, visit the
[CatyOS GitHub organization](https://github.com/CatyOS).

## Ways to Contribute

### Operating System and System Integration

- Improve the live ISO environment.
- Improve boot and installation reliability.
- Address hardware compatibility problems.
- Improve system configuration and service integration.
- Improve KDE Plasma desktop defaults.
- Investigate performance and resource consumption.

### Package Development

- Maintain existing CatyOS packages.
- Correct packaging metadata and dependency declarations.
- Improve build reliability and package validation.
- Identify unnecessary or missing dependencies.
- Improve package maintenance and update workflows.

### Application Development

- Improve native CatyOS applications.
- Resolve application crashes and functional issues.
- Improve accessibility and user experience.
- Improve application performance and maintainability.
- Contribute tests and application documentation.

### Testing and Quality Assurance

- Test ISO images on physical hardware.
- Test virtual machine compatibility.
- Validate live-session behavior.
- Test Calamares installation in disposable environments.
- Verify updates on installed systems.
- Identify regressions and provide reproducible reports.

### Design and Artwork

- Improve wallpapers, icons and visual assets.
- Improve desktop consistency.
- Improve application interfaces.
- Contribute properly licensed artwork.
- Improve website accessibility and usability.

### Documentation

- Improve installation and development guides.
- Correct outdated technical information.
- Document troubleshooting procedures.
- Improve explanations of system components.
- Make existing documentation easier to understand.

## Getting Started

Read the documentation for the repository you intend
to contribute to before making changes.

For operating system and package development:

- [ISO README](README.md)
- [Technical Architecture Handbook](allaboutiso.readme)
- [Package Repository](https://github.com/CatyOS/catyos-packages)

The ISO and package repositories are designed to work
together within a shared development workspace.

### Development Requirements

Operating system development generally requires:

- A Linux development host.
- Git and Podman.
- Bash and Python 3.
- Sufficient memory and storage.
- Administrative access for ISO assembly.
- An internet connection.

Fedora is the primary tested development host.

Other repositories may have different requirements.
Consult their individual documentation before setup.

## Development Workflow

### 1. Choose a Contribution

Review existing issues before starting work.

For substantial features, architectural changes or new
dependencies, discuss the proposed implementation with
the maintainers before investing significant effort.

Small corrections and clearly scoped bug fixes can
normally proceed through the standard pull request workflow.

### 2. Fork and Clone

Fork the repository you intend to modify using GitHub.

For ISO development, clone your fork:

```bash
git clone https://github.com/YOUR_USERNAME/catyos-iso.git
cd catyos-iso

git remote add upstream https://github.com/CatyOS/catyos-iso.git
```

Replace `YOUR_USERNAME` with your GitHub username.

Package and ISO developers should follow the shared
workspace setup documented in the ISO README.

### 3. Create a Development Branch

Synchronize with the upstream project:

```bash
git fetch upstream
git switch main
git merge --ff-only upstream/main
```

Create a dedicated branch:

```bash
git switch -c fix/short-description
```

Other suitable branch names include:

```text
feat/feature-name
docs/documentation-topic
refactor/component-name
test/test-description
```

Keep unrelated changes in separate branches.

### 4. Implement the Change

Understand the existing implementation before modifying it.

Prefer targeted, reliable changes over unnecessary
rewrites or architectural replacements.

Preserve existing behavior unless the contribution
explicitly intends to change it.

### 5. Validate the Implementation

Run the relevant build, application or integration tests.

Review the changes:

```bash
git status --short
git diff
git diff --check
```

A successful build does not necessarily establish
correct runtime behavior.

### 6. Commit and Push

Stage only the files associated with the contribution:

```bash
git add PATH_TO_CHANGED_FILE
git commit -m "fix(component): describe the correction"
git push -u origin fix/short-description
```

Replace the example file path, branch name and commit
description with the actual contribution details.

### 7. Open a Pull Request

Submit the pull request against the corresponding
CatyOS repository.

Describe the problem, implementation, validation
results and any remaining limitations.

External contributors should use pull requests.
Authorized maintainers may use the project's established
maintainer workflow.

## Engineering Standards

### General Requirements

- Keep changes focused on a clearly defined problem.
- Follow existing repository conventions.
- Avoid unrelated formatting or structural changes.
- Use descriptive identifiers and meaningful error messages.
- Document non-obvious implementation decisions.
- Handle expected failures explicitly.
- Avoid unnecessary dependencies.
- Preserve backward compatibility where practical.

### Shell Scripts

- Use clear and maintainable shell syntax.
- Quote paths and variable expansions appropriately.
- Validate required files, directories and commands.
- Handle failures without silently continuing.
- Avoid unnecessary privileged operations.
- Preserve existing locking and cleanup mechanisms.
- Use ShellCheck where applicable.

### Package Development

- Keep `PKGBUILD` and `.SRCINFO` consistent.
- Declare build-time and runtime dependencies correctly.
- Preserve approved package validation procedures.
- Respect upstream licensing requirements.
- Update package versions or release numbers appropriately.
- Do not replace published package contents under an
  unchanged package filename.

### Build Infrastructure

CatyOS uses separate package and ISO build environments.

Contributions must preserve the integrity of existing
build controls, including:

- Pinned container images.
- Approved dependency snapshots.
- Package version and transaction validation.
- Builder initialization verification.
- Package cache management.
- Repository locking.
- Transactional publication.
- Package signature verification.
- Build provenance and artifact validation.

Do not bypass validation to make a failed operation appear
successful.

Changes to build architecture, trust configuration or
repository infrastructure require careful maintainer review.

## Commit Conventions

CatyOS uses descriptive commit messages following the
Conventional Commits format:

```text
type(scope): short description
```

### Commit Types

| Type | Purpose |
| --- | --- |
| `feat` | Introduce functionality |
| `fix` | Correct a defect |
| `docs` | Modify documentation |
| `refactor` | Improve implementation without intended behavioral changes |
| `perf` | Improve performance |
| `test` | Add or improve tests |
| `build` | Modify build or packaging infrastructure |
| `ci` | Modify automation or CI configuration |
| `chore` | Routine maintenance |

### Examples

```text
fix(updater): correct runtime dependency declaration
feat(help-center): add diagnostic information
docs(iso): improve build instructions
fix(installer): correct live-session cleanup
build(packages): improve metadata validation
perf(iso): reduce unnecessary build operations
```

Each commit should represent a coherent change.

Avoid combining unrelated bug fixes, documentation changes
and feature implementations into a single commit.

Use a commit description that explains the actual change
rather than generic messages such as `update` or `fixed`.

See [Conventional Commits](https://www.conventionalcommits.org/)
for the complete specification.

## Testing Requirements

Testing should be proportional to the scope and risk
of the contribution.

### Package Changes

- Validate package metadata.
- Compile the affected package successfully.
- Verify required runtime dependencies.
- Inspect the generated package contents.
- Test the affected functionality where possible.
- Confirm that unrelated package behavior is preserved.

### ISO and System Changes

- Verify the relevant build configuration.
- Generate an ISO when required by the change.
- Test the resulting live environment.
- Verify affected system services and desktop behavior.
- Test relevant BIOS or UEFI behavior when boot
  configuration changes.
- Validate installation-related changes in a
  disposable virtual machine or test system.

### Application Changes

- Verify successful compilation or application startup.
- Test the modified functionality.
- Check common failure conditions.
- Inspect affected user interface behavior.
- Check for relevant regressions.

### Documentation Changes

- Validate Markdown formatting.
- Verify relative and external links.
- Check commands for syntax and consistency.
- Distinguish tested behavior from proposed procedures.
- Ensure that private information is not included.

Documentation-only contributions do not normally
require rebuilding the complete ISO.

## Submitting Pull Requests

A pull request should contain:

- A clear and descriptive title.
- The problem or motivation behind the change.
- A summary of the implementation.
- Relevant issue references.
- Tests performed and their results.
- Known limitations or outstanding work.

Include screenshots for relevant visual changes and
diagnostic output for relevant technical fixes.

### Pull Request Checklist

- [ ] The contribution belongs to the correct repository.
- [ ] Changes are limited to the intended scope.
- [ ] Existing implementation conventions are respected.
- [ ] Commit messages describe meaningful changes.
- [ ] Relevant validation has been performed.
- [ ] Documentation is updated where required.
- [ ] No credentials or private information are included.
- [ ] Relevant third-party licenses are respected.
- [ ] Remaining limitations are clearly disclosed.

Maintainers may request revisions, additional testing
or implementation changes before merging a contribution.

Submitting a pull request does not guarantee acceptance.

## Reporting Bugs

Use the issue tracker of the repository responsible
for the affected component.

Search existing issues before opening a new report.

A useful bug report contains:

### Description

Explain the problem clearly and concisely.

### Environment

Provide relevant information, such as:

- CatyOS release or build version.
- Physical hardware or virtualization platform.
- Host operating system for build-related issues.
- CPU architecture.
- Podman version, when relevant.
- Live or installed system.
- Relevant application or package version.

### Steps to Reproduce

Provide numbered steps that reproduce the problem.

### Expected Behavior

Describe what should happen.

### Actual Behavior

Describe what happens instead.

### Diagnostic Information

Provide relevant logs, terminal output or screenshots.

For build-related failures, identify the failed operation
and whether documented recovery procedures were attempted.

Review all diagnostic information before sharing it.
Remove credentials, personal information, authentication
tokens and private infrastructure details.

## Proposing Features

Feature requests should explain the problem being solved,
not only the proposed implementation.

Include:

- The problem or user requirement.
- The intended audience.
- Expected behavior.
- Proposed implementation, if available.
- Potential alternatives.
- Dependencies and maintenance implications.
- Possible compatibility or security concerns.

Significant changes to the distribution architecture
should be discussed with maintainers before implementation.

Not every feature request will be appropriate for CatyOS.

## Security

Security-sensitive contributions require particular care.

Never include:

- Private signing keys.
- Authentication tokens.
- Passwords or credentials.
- Private environment configuration.
- Sensitive infrastructure information.
- Unreviewed diagnostic logs.

Do not disable package signature verification, bypass
repository integrity checks or weaken authentication
mechanisms to resolve development problems.

Report suspected vulnerabilities privately using GitHub's
private vulnerability reporting feature when enabled.

If private vulnerability reporting is unavailable,
contact a maintainer through an established project
communication channel.

Do not publish exploitable vulnerability details in
a public issue before maintainers can investigate them.

Official production signing and release infrastructure
are restricted maintainer responsibilities.

## Documentation Standards

Documentation should be accurate, accessible and maintained
alongside the relevant implementation.

- Use clear Markdown headings and formatting.
- Prefer practical, reproducible commands.
- Explain prerequisites and expected outcomes.
- Distinguish recommendations from verified requirements.
- Identify operations that modify or erase data.
- Avoid hardcoded personal paths and private identifiers.
- Do not present temporary development state as permanent
  architecture.
- Avoid including historical debugging records unless
  they provide useful troubleshooting guidance.

The repository README introduces the project and its
primary workflows.

The technical handbook documents detailed architecture,
engineering decisions and build infrastructure.

## Artwork and Licensing

CatyOS incorporates original project components and
third-party open-source software.

Contributors must:

- Respect the license applicable to each component.
- Retain required copyright and attribution notices.
- Identify third-party artwork and its source.
- Provide the applicable license for contributed assets.
- Avoid submitting material without appropriate rights.

Do not assume that every repository, package or artwork
asset is distributed under the same license.

For repository-wide licensing questions, consult the
maintainers before contributing material whose licensing
status is unclear.

## Community Expectations

CatyOS aims to maintain a constructive and respectful
development environment.

Contributors are expected to:

- Communicate respectfully.
- Discuss technical disagreements constructively.
- Provide evidence when reporting technical problems.
- Respect the work of other contributors and upstream
  projects.
- Avoid harassment, personal attacks and discrimination.
- Accept constructive review and feedback.

Technical decisions should be based on project requirements,
maintainability, security and demonstrated behavior.

## Additional Resources

- [CatyOS GitHub Organization](https://github.com/CatyOS)
- [ISO Documentation](README.md)
- [Technical Architecture Handbook](allaboutiso.readme)
- [ISO Issue Tracker](https://github.com/CatyOS/catyos-iso/issues)
- [Official ISO Releases](https://gitlab.com/catyos1/releases)
- [Arch Linux Wiki](https://wiki.archlinux.org/)
- [ArchISO Documentation](https://wiki.archlinux.org/title/Archiso)
- [KDE Developer Documentation](https://develop.kde.org/)
- [Podman Documentation](https://docs.podman.io/)

Thank you for helping improve CatyOS.
