#!/bin/sh
# Exports the audio fixture as a native macOS app and runs it with the Dummy audio driver.
# Exit status: 0 only if the fixture wrote a fresh report and reported no failures.
set -eu
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd); root="$here/../.."
G="$root/.tools/Godot.app/Contents/MacOS/Godot"
report="$HOME/Library/Application Support/Godot/app_userdata/AudioFixture/audio_report.json"
cleanup() { rm -rf "$here/fixture/tpl" "$here/fixture/.godot"; }
trap cleanup EXIT
rm -rf "$here/fixture/sound"; cp -R "$root/sound" "$here/fixture/sound"; rm -rf "$here/fixture/sound/tools"
mkdir -p "$here/fixture/tpl" /private/tmp/vesperwake-audio-test
cp "$root/.tools/export_templates/4.8.stable/macos.zip" "$here/fixture/tpl/"
# An old report must never be mistaken for this run's result.
rm -f "$report"
cd "$here/fixture"; "$G" --headless --import >/dev/null 2>&1; "$G" --headless --export-release macOS
status=0
/private/tmp/vesperwake-audio-test/AudioFixture.app/Contents/MacOS/AudioFixture --headless --audio-driver Dummy --quit-after 100000 || status=$?
if [ ! -f "$report" ]; then
	echo "AUDIO FIXTURE FAIL: no fresh report was written (app exit status $status)" >&2
	exit 1
fi
cp "$report" "$here/report.json"
if [ "$status" -ne 0 ]; then
	echo "AUDIO FIXTURE FAIL: app exited with status $status; see $here/report.json" >&2
	exit "$status"
fi
echo "AUDIO FIXTURE PASS"
