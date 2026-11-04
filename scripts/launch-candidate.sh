#!/usr/bin/env bash
# Launch this checkout with freshly built, audited native modules and
# candidate-owned settings/cache. This is not an OS sandbox.
set -Eeuo pipefail

fail() {
    printf 'collective candidate: %s\n' "$1" >&2
    exit "${2:-2}"
}

script_path=$(realpath -- "${BASH_SOURCE[0]}") ||
    fail "could not resolve launcher path"
script_dir=$(dirname -- "$script_path")
root=$(realpath -- "$script_dir/..") ||
    fail "could not resolve checkout root"

[[ -f "$root/shell.qml" ]] ||
    fail "shell.qml not found under $root"
[[ -d "$root/qml/Caelestia/Blobs" ]] ||
    fail "Caelestia.Blobs module directory is missing under $root/qml"
[[ -d "$root/qml/Collective/Media" ]] ||
    fail "Collective.Media module directory is missing under $root/qml"

for tool in qs cmake ninja c++ python3 readelf realpath uname; do
    command -v "$tool" >/dev/null 2>&1 ||
        fail "required command '$tool' was not found in PATH" 127
done

: "${HOME:?HOME must be set}"
state_home="${XDG_STATE_HOME:-$HOME/.local/state}"
cache_home="${XDG_CACHE_HOME:-$HOME/.cache}"
candidate_id=$(basename -- "$root")
candidate_state="$state_home/collective-candidates/$candidate_id"
settings_dir="$candidate_state/config"
cache_dir="$cache_home/collective-candidates/$candidate_id"

mkdir -p -- "$candidate_state" "$cache_dir" ||
    fail "could not create candidate state/cache directories" 1

# Seed candidate-owned settings once. Never write back to live settings.
if [[ ! -d "$settings_dir" ]]; then
    mkdir -p -- "$settings_dir" ||
        fail "could not create $settings_dir" 1
    if [[ -d "$HOME/.config/collective" ]]; then
        cp -a -- "$HOME/.config/collective/." "$settings_dir/" ||
            fail "could not seed settings from ~/.config/collective" 1
    fi
fi

build_dir=""
stage_dir=""
stage_ready=0

cleanup() {
    local status=$?

    if [[ -n "$build_dir" && -d "$build_dir" ]]; then
        rm -rf -- "$build_dir"
    fi

    if (( ! stage_ready )) && [[ -n "$stage_dir" && -d "$stage_dir" ]]; then
        rm -rf -- "$stage_dir"
    fi

    return "$status"
}
trap cleanup EXIT

# Give every launch its own build and stage. Never replace artifacts that
# another candidate instance might already be using.
build_dir=$(mktemp -d "$cache_dir/native-build.XXXXXX") ||
    fail "could not create temporary native build directory" 1
stage_dir=$(mktemp -d "$cache_dir/native-stage.XXXXXX") ||
    fail "could not create temporary native staging directory" 1

printf '%s\n' 'Building candidate native QML modules...'

cmake -S "$root/plugin" \
    -B "$build_dir" \
    -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr ||
    fail "native CMake configuration failed; candidate was not launched" 1

cmake --build "$build_dir" --parallel ||
    fail "native module build failed; candidate was not launched" 1

DESTDIR="$stage_dir" cmake --install "$build_dir" ||
    fail "native module staging failed; candidate was not launched" 1

[[ -d "$stage_dir/usr/Collective/Media" ]] ||
    fail "staged Collective.Media module is missing" 1
[[ -d "$stage_dir/usr/Caelestia/Blobs" ]] ||
    fail "staged Caelestia.Blobs module is missing" 1

printf '%s\n' 'Auditing freshly staged native modules...'

python3 "$root/scripts/native-module-audit.py" \
    "$stage_dir/usr" \
    --machine "$(uname -m)" ||
    fail "native module audit failed; candidate was not launched" 1

# Only a successfully audited stage is eligible for use.
stage_ready=1
rm -rf -- "$build_dir"
build_dir=""

export QML_IMPORT_PATH="$stage_dir/usr:$root/qml"
export COLLECTIVE_SETTINGS_DIR="$settings_dir"
export COLLECTIVE_CACHE_DIR="$cache_dir"

printf 'Collective candidate root: %s\n' "$root"
printf 'Candidate native modules: %s\n' "$stage_dir/usr"
printf 'Candidate settings: %s\n' "$settings_dir"
printf 'Candidate writable cache: %s\n' "$cache_dir"
printf '%s\n' 'WARNING: stop the live Collective instance first. This candidate still uses real compositor IPC and system controls.'

# Preserve the successful stage for this candidate instance.
trap - EXIT
exec qs -p "$root/shell.qml" "$@"
