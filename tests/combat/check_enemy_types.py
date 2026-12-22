"""Check enemy declarations and consumers with Godot's strict member warnings.

Run with python3 tests/combat/check_enemy_types.py. Only the temporary project
has these warning settings. Godot 4.8 can exit zero after a parse error.
"""

import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MODELS = ("gameplay/foe.gd", "gameplay/fighter.gd", "gameplay/boss.gd")
CONSUMERS = ("main.gd", "gameplay/smoke.gd")
PROJECT = """config_version=5
[debug]
gdscript/warnings/unsafe_property_access=2
gdscript/warnings/unsafe_method_access=2
"""

# Exercise both warning settings and real nested types before trusting the parser.
PROBE = """extends RefCounted
const Foe = preload("res://gameplay/foe.gd")
const Boss = preload("res://gameplay/boss.gd")
func probe(foe: Foe, attack: Boss.Attack, stage: Boss.Stage) -> void:
	foe.agex += 1
	print(attack.sped)
	stage.missing_method()
"""
ACCESS = re.compile(
    r'^SCRIPT ERROR: Parse Error: The (?:property|method) "([^"]+)" is not present '
    r'on the inferred type "([^"]+)" .*\(Warning treated as error\.\)$'
)
# Dynamic UI, controls and other game services are outside the enemy model.
# Exempt only known unrelated receiver types in consumers, never model scripts.
UNRELATED = {"Variant", "InputEvent", "Resource", "Node"}


def check(project, script, expected=(), parse_exit=0):
    result = subprocess.run(
        [ROOT / "scripts/godot", "--headless", "--path", project,
         "--log-file", project / "check.log", "--check-only", "--script", "res://" + script],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=30,
    )
    lines = result.stdout.splitlines()
    rejected = False
    found = []
    errors = []
    for i, line in enumerate(lines):
        match = ACCESS.fullmatch(line)
        if match:
            rejected = True
            member, receiver = match.groups()
            if script in CONSUMERS and receiver in UNRELATED:
                continue
            found.append((member, receiver))
            errors.extend(lines[i:i + 2])
        elif line == f'ERROR: Failed to load script "res://{script}" with error "Parse error".':
            continue
        elif "ERROR" in line or "Parse Error" in line:
            raise SystemExit(f"Unexpected Godot error checking {script}\n{result.stdout}")

    # Some builds only log a parse error. Calibrate the exit status on the
    # known-bad probe, and require a clean exit for scripts without diagnostics.
    allowed = (0, 1) if expected else ((parse_exit,) if rejected else (0,))
    if (result.returncode not in allowed or "Godot Engine v" not in result.stdout
            or rejected != ('with error "Parse error".' in result.stdout)):
        raise SystemExit(f"Godot check failed for {script} (exit {result.returncode})\n{result.stdout}")
    if sorted(found) != sorted(expected):
        raise SystemExit(f"Unexpected member diagnostics for {script}\n" + "\n".join(errors or lines))
    return result.returncode


def main():
    with tempfile.TemporaryDirectory(prefix="vesperwake-types-") as directory:
        project = Path(directory)
        (project / "project.godot").write_text(PROJECT)
        # Preloads can cross directories, including transitive art and audio dependencies.
        scripts = subprocess.check_output(
            ["git", "ls-files", "-z", "--", "*.gd"], cwd=ROOT, text=True,
        )
        for path in scripts.rstrip("\0").split("\0"):
            (project / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / path, project / path)
        # The pilot also accepts a fake game in its own tests. Bind its real host
        # here so chained reads like game.current_boss().hp have a known type.
        pilot = project / "gameplay/smoke.gd"
        source = pilot.read_text()
        if source.count("\nvar game\n") != 1:
            raise SystemExit("Update the smoke pilot host binding in check_enemy_types.py")
        pilot.write_text(source.replace("\nvar game\n", "\nvar game: Main\n")
                         + '\nconst Main = preload("res://main.gd")\n')

        (project / "probe.gd").write_text(PROBE)
        parse_exit = check(project, "probe.gd", [
            ("agex", "res://gameplay/foe.gd"), ("sped", "Attack"), ("missing_method()", "Stage"),
        ])
        for script in MODELS + CONSUMERS:
            check(project, script, parse_exit=parse_exit)
            print("ok   strict enemy access in", script)


if __name__ == "__main__":
    main()
