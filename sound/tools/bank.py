"""Read the bank inventory shared with the Godot score."""
import json
from pathlib import Path

SOUND = Path(__file__).resolve().parent.parent
BANK = json.loads((SOUND / "bank.json").read_text())
OUTPUT = SOUND / "bank"
