# VESPERWAKE sound
All audio is original, synthesized with numpy (no samples, no downloads, no attribution needed).
Rebuild: `python3 -I -c "import sys;sys.path.insert(0,'tools');import runpy;runpy.run_path('tools/music.py',run_name='__main__')"` (needs numpy + ffmpeg/libvorbis), same for `tools/sfx.py`.
Open the project once in the Godot editor (or run `Godot --headless --import`) so bank/*.ogg|wav are imported before export.
Interface: `score.gd` (see header). Motif "wake" = A D F E D (D minor; major in victory, Phrygian b2 in boss).
