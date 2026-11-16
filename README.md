# Collective

Collective is a Quickshell-based desktop shell and interaction environment. This repository snapshot starts the new **Collective 0.1.0** version line and includes the panel/modules, searchable shell UI, drawers, Stage experiences, settings/services, compositor adapters, Python helpers, tests, and native Qt Quick modules.

The `0.1.0` version starts Collective’s reset release line. The manifest’s `auditBaseline` field is internal compatibility metadata used only to retain historical source-audit coverage; it is not the product version.

> **Development status:** Hyprland is the only supported compositor backend. Other compositor integrations have been retired or are unsupported. Support is capability-based; adapter presence does not imply every feature has been runtime-tested.

## Release versioning

Collective follows Semantic Versioning 2.0.0: **MAJOR** for incompatible changes, **MINOR** for backward-compatible features, and **PATCH** for backward-compatible fixes. Strict `MAJOR.MINOR.PATCH` syntax is required; optional SemVer prerelease/build metadata is supported. New feature work after `0.1.0` advances to `0.2.0`; fixes within the current `0.1.x` line use patch increments.

## Project goals

- Preserve the current shell's features and visual/interaction contracts while improving code quality and performance.
- Keep shared UI independent of compositor-specific command names and data formats.
- Isolate native state, actions, layout hints, and optional features in replaceable adapters with explicit capabilities.
- Make adding, testing, and retiring a compositor a localized operation.
- Keep tests, release checks, architecture documentation, and this README aligned with the implementation.

## Features

- Panel and modules for workspaces/contexts, media, audio, connectivity, power profiles, system status, tray, and other shell integrations.
- Search and top drawers, including the Collective Hub and configuration/presentation controls.
- Stage with workspace/window-oriented experiences and persistent media playback.
- MPRIS-aware media presentation, playback controls, adaptive artwork, and wallpaper-aware shell materials.
- Settings with global defaults and per-monitor overrides.
- Adaptive bottom Dock for pinned and running applications, with app groups, pin reordering, and edge-reveal auto-hide.
- Native Qt Quick components for the SDF blob material and embedded media rendering.
- Compositor-aware state/action support through a shared facade and backend implementations.
- Screenshot routing for supported compositor paths and optional compositor-specific tools.

Feature availability depends on compositor capabilities and installed system utilities. The source contract and per-backend behavior are the source of truth; a shared UI control should not imply support where the selected backend cannot provide it.

## Architecture map

| Area | Location | Responsibility |
|---|---|---|
| Composition root | `shell.qml` | Shared services, IPC handlers, and per-output setup |
| Bar and modules | `Bar.qml`, `modules/` | Visible modules, theme tokens, and entry points |
| Shell surfaces | `components/ShellSurface.qml`, `components/PopoutHost.qml`, `components/SearchDrawer.qml` | Full-output material/input surface, drawer choreography, and Search |
| Dock | `components/Dock.qml` | Per-output pinned/running application dock, app groups, focus and launch interactions |
| Stage | `components/StageSurface.qml`, `components/stage/`, `services/StageController.qml` | Stage rendering, experiences, and lifecycle |
| Compositor facade/adapters | `services/CompositorState.qml`, `services/*State.qml` | Normalized compositor state, operations, and capability reporting |
| Shared state/services | `services/` | Settings, statistics, notifications, media, networking, and policy |
| External helpers | `scripts/` | Bounded system probes, compositor bridges, media/search, screenshots, and release validation |
| Native QML modules | `plugin/src/`, `qml/` | `Caelestia.Blobs` and `Collective.Media` |
| Tests and release checks | `tests/`, `scripts/release-audit.py`, `scripts/stage-release-audit.py` | Regression checks and source/release invariants |
| Restructuring plan | `docs/RESTRUCTURING-PLAN.md` | Approved workstreams, risks, and validation gates |

The intended direction is capability-oriented, not a permanent hard-coded compositor lineup. Generic UI should call the shared interface; it should not need to know which executable or IPC protocol implements an operation. The supported compositor set is Hyprland only; no other compositor backend is maintained.

## Current runtime and paths

The live installation used for the baseline audit is at:

```text
~/.config/quickshell/collective
```

Its current instance is launched as:

```sh
qs -c collective
```

The candidate launcher now makes source paths checkout-aware:

```bash
bash scripts/launch-candidate.sh
```

Before launch, it builds both native QML modules from the current checkout using CMake and Ninja, stages them under the candidate's cache directory without installing anything into the system, and audits the staged ELF binaries and their dependencies. It then starts the checked-out `shell.qml` with `qs -p`, setting `QML_IMPORT_PATH` to the freshly staged native modules first and the checkout's `qml/` directory second. Repository-owned helper scripts are resolved from `Quickshell.shellDir`. This avoids relying on potentially stale checked-in native binaries or incompatible system-wide module versions.

The native build requires CMake 3.21+, Ninja, a C++20 compiler, Qt 6.9+ development packages (Core, Qml, Quick, ShaderTools), MpvQt 1.2+ development packages, Python 3, and `readelf`.

The launcher also seeds a per-checkout settings copy under `$XDG_STATE_HOME/collective-candidates/<checkout-name>/config` (default: `~/.local/state/...`) and gives writable wallpaper/presentation caches their own directory under `$XDG_CACHE_HOME/collective-candidates/<checkout-name>` (default: `~/.cache/...`). The settings copy is seeded once from `~/.config/collective`; changes made in the candidate do not write back to that live settings directory.

**This is path/state isolation, not an OS sandbox.** The candidate still communicates with the real compositor and system services, and the installed Waypaper synchronization helper/state remains an external integration. Stop the live Collective shell before starting the candidate to avoid overlapping surfaces. Do not assume external commands are harmless merely because they came from a candidate checkout.

**Candidate shortcut note:** this checkout is launched by file path rather than as the named `collective` configuration. A compositor-global Super+Space command targeting `qs -c collective` will not open this path-launched instance. The candidate's local Stage shortcut can still close Stage once it owns keyboard focus. Use `qs -p <candidate-root> ipc call stage toggle` for candidate open/close tests; do not change the installed shortcut during this smoke test.

**Stage navigation:** the top-left Home button is now the only Home control. The redundant Home item has been removed from the right navigation on this branch; all other page destinations remain.

User settings live outside the source tree:

- Global settings: `~/.config/collective/bar.json`
- Per-monitor overrides: `~/.config/collective/monitors/<output-name>/bar.json`
- Wallpaper/palette state and caches: under `~/.cache/collective/`

Do not commit personal settings, credentials, access tokens, or machine-specific state to the source repository.

## Native modules

The QML UI imports two native modules:

- `Caelestia.Blobs`
- `Collective.Media`

The source/build entry point is `plugin/CMakeLists.txt`. The build declares CMake 3.21+, C++20, Qt 6.9+ (Core, Qml, Quick, ShaderTools), and MpvQt 1.2+. The repository also contains prebuilt Linux shared libraries; those binaries are specific to their Qt/ABI/runtime environment and should not be assumed portable to every machine. Rebuild and validate them when the toolchain or runtime differs.

Example native build (outputs to the build directory; it does not install into the live configuration):

```sh
cmake -S plugin -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build
```

To package a validated source revision, run this from a clean Git checkout:

```bash
python scripts/package-release.py
```

The packager refuses a dirty working tree, runs the full Python suite and both source audits, builds both native QML modules from the exact extracted commit tree with CMake/Ninja, overlays those fresh outputs into a temporary archive tree, and audits the resulting ELF dependency closure before creating the release archive. It writes `native-build-manifest.json` with the source commit and hashes of the native artifacts. The archive is written outside the checkout by default. This builds an artifact; it does **not** install it. Native release packaging requires the declared Qt/MpvQt development dependencies, a C++ toolchain, CMake, Ninja, and `readelf`.

Before promotion, extract the archive to a temporary directory and run the bundled read-only native compatibility preflight against its `qml/` directory:

```sh
python scripts/native-module-audit.py /path/to/extracted-release/qml --machine x86_64
```

The same audit can be run against an installed configuration's `qml/` directory after deployment to detect missing modules or unresolved ELF dependencies. The static resolver distinguishes inherited `DT_RPATH` from direct-dependency-only `DT_RUNPATH`, accounts for `LD_LIBRARY_PATH`, the `ld.so` cache, and standard library directories, and checks the architecture of the resolved dependency closure. It uses `readelf` rather than executing candidate binaries with `ldd`. It does not modify files, install libraries, rebuild modules, or replace runtime smoke testing; unusual loader configurations, glibc-hwcaps selection, secure-execution rules, and non-glibc loaders still require validation on the target system.

### Runtime payload and deployment transactions

The source archive is not the installation artifact. Build a separate runtime-only payload from the validated source archive:

```bash
python scripts/package-deploy.py /path/to/collective-source-release.tar.gz
```

The pinned `collective-deploy.json` allowlist includes the shell entry points, complete QML runtime directories, native QML modules, and required runtime helpers. It excludes development documentation, C++ build sources, tests, candidate-launch tooling, and release/audit utilities. The generated payload contains a `deployment-manifest.json` with the source commit, release identity, file hashes, sizes, and modes. Native artifact hashes are checked against `native-build-manifest.json` before the payload is written.

For everyday QML/helper-only iterations, deploy the current checkout directly without creating either source or runtime archives. The working-tree path uses the same runtime allowlist and deployment transaction engine:

```bash
python scripts/deploy-release.py working-tree-check \\
  --source-root . \\
  --target /path/to/temporary-shell-tree \\
  --transaction-root /path/to/temporary-transactions

python scripts/deploy-release.py working-tree-install \\
  --source-root . \\
  --target /path/to/temporary-shell-tree \\
  --transaction-root /path/to/temporary-transactions
```

The working-tree identity includes the checkout's HEAD commit and a digest of its Git status plus the selected runtime file paths, modes, and contents. This distinguishes different dirty working trees and prevents transaction-name collisions. The deployment manifest records the changed Git paths. Unlisted development files are not copied. Quick deployment refuses to proceed if the installed native manifest is missing, malformed, or identifies native plugin sources that differ from the recorded native build commit; in that case, use the formal source-release/build workflow above. The native artifacts included in the runtime payload must still match the native manifest hashes. The preflight command is read-only; install uses the same backup, atomic replacement, transaction record, and guarded rollback behavior as archive deployment.

Deployment commands require explicit target and transaction paths. Start with read-only preflight, then test promotion and rollback against a disposable fixture tree:

```bash
python scripts/deploy-release.py check \\
  --payload /path/to/collective-runtime.tar.gz \\
  --target /path/to/temporary-shell-tree \\
  --transaction-root /path/to/temporary-transactions

python scripts/deploy-release.py install \\
  --payload /path/to/collective-runtime.tar.gz \\
  --target /path/to/temporary-shell-tree \\
  --transaction-root /path/to/temporary-transactions

python scripts/deploy-release.py rollback \\
  --transaction /path/to/temporary-transactions/<release-id> \\
  --target /path/to/temporary-shell-tree
```

Preflight is read-only. Promotion backs up only files it will replace, verifies backup bytes and modes, preserves modes of existing files, and uses payload modes for new files. Each file is promoted through a same-directory temporary file and atomic replacement. Rollback verifies that deployed files have not changed since promotion before restoring the backup or removing newly added files. No command stops or restarts Quickshell or a service. Do not target the live installation until the fixture tests, full regression suite, and a separate deployment review have passed and live promotion is explicitly approved.

**Deployment status (2026-10-24):** Commit `fe3e74ad32272a4d3285384abfa5f7f961f2a1d0` was promoted to `~/.config/quickshell/collective`. The deployed runtime files were compared against the release archive with no differences. Quickshell started successfully, and interactive checks of the bar, Stage, Music, wallpaper picker, and workspace/window information found no regressions in the tested session. This confirms a manual deployment and smoke test on this machine; it does not establish compatibility across every supported compositor or validate automated rollback. Automated rollback and the full compositor regression matrix remain pending validation.

## Validation

At commit `fe3e74ad32272a4d3285384abfa5f7f961f2a1d0`, validation reported **252 tests passed and 1 skipped**, with both release-audit scripts passing. These source-level checks complement, but do not replace, the live smoke test and compositor-specific interaction testing.

From the repository root:

```sh
python -m pytest -q
python scripts/release-audit.py
python scripts/stage-release-audit.py
```

Some test coverage is conditional on local development dependencies or an external legacy installer baseline. Record skips and environmental limitations rather than treating them as passes. The UI regression harness uses PySide6 doubles and does not replace live Quickshell, native shader, layer-shell, D-Bus, or compositor testing.

Changes affecting runtime behavior also need a Quickshell smoke test and relevant interaction tests. For compositor changes, test the selected backend's state feed, supported actions, screenshots, workspace/window behavior, output filtering, failure/reconnect behavior, and unsupported-capability handling. For performance work, compare before and after using the same session, screens, and workload.

## Adding or retiring a compositor

When experimenting with a new compositor:

1. Implement an adapter behind the shared compositor contract and declare the capabilities it supports.
2. Normalize that compositor's workspace/context, window identity, focus, geometry, and actions at the adapter boundary.
3. Add adapter contract tests and focused tests for any native behavior or feature that differs.
4. Route optional functionality—such as screenshots—through the capability/adapter boundary rather than duplicating a list of compositor names in UI, scripts, tests, and release metadata.
5. Update this README, the architecture guide, support metadata, and release checks in the same change.
6. Validate existing retained backends to ensure the new adapter did not create regressions.

When removing a tested compositor, remove only its adapter registration, implementation, native helpers, and backend-specific tests/documentation after cross-reference checks. Keep generic UI, other adapters, and optional tools that still have an independent use. Do not declare a backend retired merely because it is not the current session.

## Change discipline

- Work on a branch or isolated candidate; keep the live configuration untouched during audits.
- Prefer small changes with one clear reason and a reviewable diff.
- Capture baseline behavior before optimization; test functionality and performance independently.
- Preserve current features unless an explicit behavior change is agreed and tested.
- Update documentation and regression checks whenever an architectural contract or supported capability changes.
- Do not remove source, native modules, or release guards until references and replacement coverage are verified.

See the [architecture reference](docs/ARCHITECTURE.md) for the current component map and target adapter boundary, and the [restructuring plan](docs/RESTRUCTURING-PLAN.md) for the ordered workstreams and acceptance criteria.
