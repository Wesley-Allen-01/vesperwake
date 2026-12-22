extends SceneTree
## Child process of startup_failure_test.gd: starts the real game with a cockpit that fails to bind
## and lets it run on its own. The game must quit with code 1. The probe never calls quit() itself
## on that path, so the exit code is the game's. It prints PROBE lines for the parent to read.

const Models = preload("res://art/models.gd")
const Cockpit = preload("res://art/ships/cockpit.gd")


# The real factory with a cockpit template whose radar screen is missing, so the real bind fails.
class BrokenCockpitModels extends "res://art/models.gd":
	func _init() -> void:
		var broken := Cockpit.build()
		broken.get_node("ScreenRadar").free()
		_templates[ShipKind.COCKPIT] = broken

var game
var factory
var orphans_before := 0
var frames := 0


func orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _initialize() -> void:
	orphans_before = orphans()
	factory = BrokenCockpitModels.new()
	game = load("res://main.tscn").instantiate()
	game.models = factory
	root.add_child(game)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 1:
		print("PROBE exterior_null=", game.exterior == null, " children=", game.get_child_count(), " processing=", game.is_processing())
	if frames > 5:
		# The game should have quit by now; a different code tells the parent it did not.
		print("PROBE game_did_not_quit")
		quit(3)
	return false


func _finalize() -> void:
	# Release the factory so its templates are freed; what remains detached belongs to the game.
	if is_instance_valid(game):
		game.models = null
	factory = null
	print("PROBE orphan_delta=", orphans() - orphans_before)
