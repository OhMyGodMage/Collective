# Collective change history

This is a concise index of recorded release notes, not an exhaustive list of every change. The release manifest remains `collective-release.json`.

## Candidate version line

- **v0.1.0 (candidate)** — Starts the reset Semantic Versioning line. Includes the Collective-native window overview, Dock application-menu relocation, strict SemVer validation, Theme Studio with persistent wallpaper-palette RGB tuning and a plum/gold default theme, and refined drawer scrolling. This candidate is not merged, released, or deployed.

## Versioning policy

- MAJOR: backward-incompatible changes.
- MINOR: backward-compatible features.
- PATCH: backward-compatible fixes.
- Prerelease and build metadata follow SemVer 2.0.0.

## Recorded releases

- **v4.0.0** — Collective Lab and animation platform changes. See [release notes](docs/releases/v4.0.0.md).
- **v4.1.0** — Stage stabilization and interaction fixes. See [release notes](docs/releases/v4.1.0.md).
- **v4.8.0** — Stage, initial Halley integration, and compositor bridge. See [release notes](docs/releases/v4.8.0.md).
- **v4.9.0** — Multi-compositor backend changes. See [release notes](docs/releases/v4.9.0.md).

## Current verified source revision

- **Commit:** `fe3e74ad32272a4d3285384abfa5f7f961f2a1d0`
- **Change:** `refactor: rename public compositor facade`
- **Verification:** 252 tests passed, 1 skipped; release and Stage audits passed. The promoted live installation also passed file comparison, startup smoke testing, and the interactive checks documented in the README. Automated rollback and a complete cross-compositor regression matrix remain unverified.

The public manifest version is now 0.1.0. The internal auditBaseline remains 4.17.4 solely to preserve historical source-audit coverage across the version reset.
