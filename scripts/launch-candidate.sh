#!/usr/bin/env bash
# Launch this checkout with local QML modules, helper paths, settings, and cache.
# This is path/state isolation, not an OS sandbox: compositor IPC and system
# controls still affect the real session.
set -Eeuo pipefail

fail() {
    printf 'collective candidate: %s\n' "$1" >&2
    exit "${2:-2}"
}

script_path=$(realpath -- "${BASH_SOURCE[0]}") || fail "could not resolve launcher path"
script_dir=$(dirname -- "$script_path")
root=$(realpath -- "$script_dir/..") || fail "could not resolve checkout root"

[[ -f "$root/shell.qml" ]] || fail "shell.qml not found under $root"
[[ -d "$root/qml/Caelestia/Blobs" ]] || fail "Caelestia.Blobs module directory is missing under $root/qml"
[[ -d "$root/qml/Collective/Media" ]] || fail "Collective.Media module directory is missing under $root/qml"
command -v qs >/dev/null 2>&1 || fail "qs was not found in PATH" 127

: "${HOME:?HOME must be set}"
state_home="${XDG_STATE_HOME:-$HOME/.local/state}"
cache_home="${XDG_CACHE_HOME:-$HOME/.cache}"
candidate_id=$(basename -- "$root")
candidate_state="$state_home/collective-candidates/$candidate_id"
settings_dir="$candidate_state/config"
cache_dir="$cache_home/collective-candidates/$candidate_id"

mkdir -p -- "$candidate_state" "$cache_dir" ||
    fail "could not create candidate state/cache directories" 1

# Seed a candidate-owned settings copy once. Never write back to live settings.
if [[ ! -d "$settings_dir" ]]; then
    mkdir -p -- "$settings_dir" || fail "could not create $settings_dir" 1
    if [[ -d "$HOME/.config/collective" ]]; then
        cp -a -- "$HOME/.config/collective/." "$settings_dir/" ||
            fail "could not seed settings from ~/.config/collective" 1
    fi
fi

# Replace, rather than extend, the inherited module path so missing candidate
# modules cannot silently fall back to the live installation.
export QML_IMPORT_PATH="$root/qml"
export COLLECTIVE_SETTINGS_DIR="$settings_dir"
export COLLECTIVE_CACHE_DIR="$cache_dir"

printf 'Collective candidate root: %s\n' "$root"
printf 'Candidate settings: %s\n' "$settings_dir"
printf 'Candidate writable cache: %s\n' "$cache_dir"
printf '%s\n' 'WARNING: stop the live Collective instance first. This candidate still uses real compositor IPC and system controls.'

exec qs -p "$root/shell.qml" "$@"
