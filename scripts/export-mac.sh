#!/bin/sh
set -eu

project_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
template="$project_dir/.tools/export_templates/4.8.stable/macos.zip"
build_dir="$project_dir/build"
app="$build_dir/Vesperwake.app"

if [ ! -f "$template" ]; then
    printf '%s\n' 'Extract templates/macos.zip from the official Godot 4.8 export templates into .tools/export_templates/4.8.stable/.' >&2
    printf '%s\n' 'https://godotengine.org/download/archive/4.8-stable/' >&2
    exit 1
fi

mkdir -p "$build_dir"
touch "$build_dir/.gdignore"
lock="$build_dir/.export-lock"
if ! mkdir "$lock"; then
    printf '%s\n' 'Could not acquire the macOS export lock in build/.export-lock.' >&2
    exit 1
fi

stage="$lock/Vesperwake.app"
previous="$lock/previous.app"

cleanup() {
    if [ -d "$previous" ] && [ ! -e "$app" ]; then
        mv -h "$previous" "$app" || return 1
    fi
    rm -rf -- "$lock"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

"$project_dir/scripts/godot" --headless --editor --import
"$project_dir/scripts/godot" --headless --export-release macOS "$stage"
/usr/bin/codesign --verify --deep --strict "$stage"

if [ -e "$app" ]; then
    mv -h "$app" "$previous"
fi
mv -h "$stage" "$app"
printf '%s\n' "$app"
