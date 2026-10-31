#!/usr/bin/env bash
set -euo pipefail

# Launch this checkout with its own QML modules, helper scripts, settings, and
# writable wallpaper cache. This is path/state isolation, not an OS sandbox:
# system controls and compositor IPC still affect the real session.

if [[ -z "${HOME:-}" ]]; then
    printf '%s\n' "collective candidate: HOME is not set" >&2
    exit 2
fi

if ! script_path="$(realpath -- "${BASH_SOURCE[0]}")"; then
    printf '%s\n' "collective candidate: could not resolve launcher path" >&2
    exit 2
fi

script_dir="$(dirname -- "$script_path")"
root="$(realpath -- "$script_dir/..")"

if [[ ! -f "$root/shell.qml" ]]; then
    printf 'collective candidate: shell.qml not found under %s\n' "$root" >&2
    exit 2
fi
if [[ ! -d "$root/qml/Caelestia/Blobs" ]]; then
    printf 'collective candidate: Caelestia.Blobs module directory is missing under %s/qml\n' "$root" >&2
    exit 2
fi
if [[ ! -d "$root/qml/Collective/Media" ]]; then
    printf 'collective candidate: Collective.Media module directory is missing under %s/qml\n' "$root" >&2
    exit 2
fi
if ! command -v qs >/dev/null 2>&1; then
    printf '%s\n' "collective candidate: qs was not found in PATH" >&2
    exit 127
fi

state_home="${XDG_STATE_HOME:-$HOME/.local/state}"
cache_home="${XDG_CACHE_HOME:-$HOME/.cache}"

candidate_id="$(basename -- "$root")"
candidate_state="$state_home/collective-candidates/$candidate_id"
settings_dir="$candidate_state/config"
cache_dir="$cache_home/collective-candidates/$candidate_id"

if ! mkdir -p -- "$candidate_state" "$cache_dir"; then
    printf '%s\n' "collective candidate: could not create candidate state/cache directories" >&2
    exit 1
fi

# Seed a candidate-owned copy of current settings once. Later changes remain
# under this checkout's state directory and never write to the live settings.
if [[ ! -d "$settings_dir" ]]; then
    if ! mkdir -p -- "$settings_dir"; then
        printf 'collective candidate: could not create %s\n' "$settings_dir" >&2
        exit 1
    fi
    if [[ -d "$HOME/.config/collective" ]]; then
        if ! cp -a -- "$HOME/.config/collective/." "$settings_dir/"; then
            printf '%s\n' "collective candidate: could not seed settings from ~/.config/collective" >&2
            exit 1
        fi
    fi
fi

# Do not inherit QML_IMPORT_PATH: a missing module must fail in this checkout
# instead of silently loading the corresponding module from the live install.
export QML_IMPORT_PATH="$root/qml"
export COLLECTIVE_SETTINGS_DIR="$settings_dir"
export COLLECTIVE_CACHE_DIR="$cache_dir"

printf 'Collective candidate root: %s\n' "$root"
printf 'Candidate settings: %s\n' "$settings_dir"
printf 'Candidate writable cache: %s\n' "$cache_dir"
printf '%s\n' "WARNING: stop the live Collective instance first. This candidate still uses real compositor IPC and system controls."

exec qs -p "$root/shell.qml" "$@"
