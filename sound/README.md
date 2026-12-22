# VESPERWAKE sound
All audio is original, synthesized with numpy (no samples, no downloads, no attribution needed).
Rebuild: `python3 -I -c "import sys;sys.path.insert(0,'tools');import runpy;runpy.run_path('tools/music.py',run_name='__main__')"` (needs numpy + ffmpeg/libvorbis), same for `tools/sfx.py`.
Open the project once in the Godot editor (or run `Godot --headless --import`) so bank/*.ogg|wav are imported before export.
Tests: `python3 -m unittest discover -s tests/python -v` checks the DSP kit and SFX synth (needs numpy). `sh tests/audio/run.sh` runs the native audio fixture. See `docs/testing.md`.
`bank.json` owns tempo and output filenames for the runtime and both bake tools. After editing it, rebuild the bank and reimport before export. `score_catalog.gd` defines the typed cue, stem and phase IDs and their playback policy. Motif "wake" = A D F E D (D minor; major in victory, Phrygian b2 in boss).
