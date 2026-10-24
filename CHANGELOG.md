# Collective change history

This is a concise index of recorded release notes, not an exhaustive list of every change. The release manifest remains `collective-release.json`.

## Recorded releases

- **v4.0.0** — Collective Lab and animation platform changes. See [release notes](docs/releases/v4.0.0.md).
- **v4.1.0** — Stage stabilization and interaction fixes. See [release notes](docs/releases/v4.1.0.md).
- **v4.8.0** — Stage, initial Halley integration, and compositor bridge. See [release notes](docs/releases/v4.8.0.md).
- **v4.9.0** — Multi-compositor backend changes. See [release notes](docs/releases/v4.9.0.md).

## Current verified source revision

- **Commit:** `fe3e74ad32272a4d3285384abfa5f7f961f2a1d0`
- **Change:** `refactor: rename public compositor facade`
- **Verification:** 252 tests passed, 1 skipped; release and Stage audits passed. The promoted live installation also passed file comparison, startup smoke testing, and the interactive checks documented in the README. Automated rollback and a complete cross-compositor regression matrix remain unverified.

The current manifest version is 4.17.4. A dedicated v4.17.4 release-note entry has not yet been added.
