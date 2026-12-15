#!/bin/sh
# Reproduce: copies sound/ into fixture, exports native macOS app to /private/tmp, runs with Dummy audio.
set -eu
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd); root="$here/../.."
G="$root/.tools/Godot.app/Contents/MacOS/Godot"
rm -rf "$here/fixture/sound"; cp -R "$root/sound" "$here/fixture/sound"; rm -rf "$here/fixture/sound/tools"
mkdir -p "$here/fixture/tpl" /private/tmp/vesperwake-audio-test
cp "$root/.tools/export_templates/4.8.stable/macos.zip" "$here/fixture/tpl/"
cd "$here/fixture"; "$G" --headless --import >/dev/null 2>&1; "$G" --headless --export-release macOS
/private/tmp/vesperwake-audio-test/AudioFixture.app/Contents/MacOS/AudioFixture --headless --audio-driver Dummy --quit-after 100000
cp "$HOME/Library/Application Support/Godot/app_userdata/AudioFixture/audio_report.json" "$here/report.json"
rm -rf "$here/fixture/tpl" "$here/fixture/.godot"
