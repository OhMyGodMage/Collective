#!/usr/bin/env fish
# Launch this checkout using its own QML modules, helper scripts, settings, and
# writable wallpaper cache. This is path/state isolation, not an OS sandbox:
# system controls and compositor IPC still affect the real session.

set -l script_path (realpath (status filename))
if test -z "$script_path"
    echo "collective candidate: could not resolve launcher path" >&2
    exit 2
end

set -l script_dir (dirname "$script_path")
set -l root (realpath "$script_dir/..")

if not test -f "$root/shell.qml"
    echo "collective candidate: shell.qml not found under $root" >&2
    exit 2
end
if not test -d "$root/qml/Caelestia/Blobs"
    echo "collective candidate: Caelestia.Blobs module directory is missing under $root/qml" >&2
    exit 2
end
if not test -d "$root/qml/Collective/Media"
    echo "collective candidate: Collective.Media module directory is missing under $root/qml" >&2
    exit 2
end
if not type -q qs
    echo "collective candidate: qs was not found in PATH" >&2
    exit 127
end

set -l state_home "$XDG_STATE_HOME"
if test -z "$state_home"
    set state_home "$HOME/.local/state"
end

set -l cache_home "$XDG_CACHE_HOME"
if test -z "$cache_home"
    set cache_home "$HOME/.cache"
end

set -l candidate_id (basename "$root")
set -l candidate_state "$state_home/collective-candidates/$candidate_id"
set -l settings_dir "$candidate_state/config"
set -l cache_dir "$cache_home/collective-candidates/$candidate_id"

mkdir -p "$candidate_state" "$cache_dir"
if test $status -ne 0
    echo "collective candidate: could not create candidate state/cache directories" >&2
    exit 1
end

# Seed a candidate-owned copy of the current settings once. Subsequent changes
# stay in this checkout's sandbox and never write the live settings directory.
if not test -d "$settings_dir"
    mkdir -p "$settings_dir"
    if test $status -ne 0
        echo "collective candidate: could not create $settings_dir" >&2
        exit 1
    end
    if test -d "$HOME/.config/collective"
        cp -a "$HOME/.config/collective/." "$settings_dir/"
        if test $status -ne 0
            echo "collective candidate: could not seed settings from ~/.config/collective" >&2
            exit 1
        end
    end
end

# Do not inherit QML_IMPORT_PATH: a missing module must fail in this checkout
# instead of silently loading the corresponding module from the live install.
set -lx QML_IMPORT_PATH "$root/qml"
set -lx COLLECTIVE_SETTINGS_DIR "$settings_dir"
set -lx COLLECTIVE_CACHE_DIR "$cache_dir"

echo "Collective candidate root: $root"
echo "Candidate settings: $settings_dir"
echo "Candidate writable cache: $cache_dir"
echo "WARNING: stop the live Collective instance first. This candidate still uses real compositor IPC and system controls."

exec qs -p "$root/shell.qml" $argv
