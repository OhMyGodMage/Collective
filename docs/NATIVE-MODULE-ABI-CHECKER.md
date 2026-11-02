# Installed Quickshell native-module ABI check

## Purpose

`scripts/native-module-audit.py` is the release-time static ELF preflight. This checker runs the same dependency-closure audit against the installed Quickshell QML tree so a system-library upgrade can be detected without rebuilding or replacing anything.

## Manual check

```bash
python scripts/check-installed-native-abi.py \
  --root "$HOME/.config/quickshell/collective/qml" \
  --json "$HOME/.cache/collective-native-abi-report.json"
```

Exit codes:

- `0` — all expected native modules and their statically resolved dependencies passed.
- `1` — a module is missing, an ELF architecture check failed, or a required shared-library dependency could not be resolved.
- `2` — the checker could not run, the installed QML root was invalid, or the optional report could not be written.

Successful checks are silent so a post-transaction hook does not add noise. Failures identify the module/artifact and unresolved dependency on standard error. The checker is read-only apart from an explicitly requested JSON report.

## Pacman hook integration

`packaging/pacman-hooks/90-collective-native-abi.hook.example` is an inactive template. Before enabling it:

1. Install both `scripts/check-installed-native-abi.py` and `scripts/native-module-audit.py` under `/usr/local/lib/collective/` so the checker can load its resolver from the same directory.
2. Replace the example home-directory path in the hook with the actual absolute installed QML path. Pacman hooks run as root; do not rely on `~`, `$HOME`, or an interactive shell.
3. Copy the completed file to `/etc/pacman.d/hooks/90-collective-native-abi.hook`.
4. Run the checker manually against the exact same root before enabling the hook.

The template uses a post-transaction package trigger with `Target = *`. This is intentionally broad: a transitive library can be replaced by a package whose name is not known to the checker. The audit itself is bounded to Collective's two native QML modules and their dependency closure. The hook is diagnostic only; it does not block or roll back completed package transactions.

A nonzero result reports the problem but must not attempt a repair. Prepare any repaired candidate through the normal source-build, native audit, runtime-package, preflight, and fixture deployment workflow, then explicitly decide whether to promote it.

## Interpretation and limitations

This is a static compatibility warning, not proof that Quickshell is currently failing. It reuses the release audit's `readelf`-based resolver and therefore avoids executing candidate binaries with `ldd`. The resolver accounts for `DT_RPATH`, direct-dependency `DT_RUNPATH`, `LD_LIBRARY_PATH`, the `ld.so` cache, and standard library directories. It may not model every loader detail, including glibc-hwcaps selection, secure-execution rules, or non-glibc loaders. Confirm an alert against the actual loader/runtime before rebuilding.

No package hook is installed by this change. No live Quickshell files, services, package state, or running process are modified.
