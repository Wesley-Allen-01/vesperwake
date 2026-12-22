extends RefCounted
## VESPERWAKE ship art entry point (original procedural art, no external assets).
##
## Contract:
##   const Models = preload("res://art/models.gd")
##   var models = Models.new()
##   var ship: Node3D = models.make_ship(Models.ShipKind.PLAYER)   # null, with an error, if it cannot be built
##   models.animate_ship(ship, throttle_0_to_1, evolved, time_seconds)   # every frame
##   models.reset_ship(ship, evolved)                                    # on a new run
##
## All ships: nose -Z, up +Y, centred. Hull lengths: player 10, enemy 8, boss 55.
## Cockpit: parent to the Camera3D at identity (near ~0.05, vertical FOV ~75).
## The boss unfurls over the 8 s after its first animated frame.
## Meshes and materials are built once per kind and shared by every instance;
## per-instance looks use shader instance uniforms, so swarms stay cheap.

const Player = preload("res://art/ships/player_ship.gd")
const Enemy = preload("res://art/ships/enemy_ship.gd")
const Boss = preload("res://art/ships/boss_ship.gd")
const Cockpit = preload("res://art/ships/cockpit.gd")
const ShipArt = preload("res://art/ships/ship_art.gd")

enum ShipKind { PLAYER, ENEMY, BOSS, COCKPIT }

## Each kind's script builds the node tree (static build()) and, constructed on a built ship,
## is that ship's typed art record. One table, so a kind cannot be built without being animated.
const ART_SCRIPTS := {
	ShipKind.PLAYER: Player,
	ShipKind.ENEMY: Enemy,
	ShipKind.BOSS: Boss,
	ShipKind.COCKPIT: Cockpit,
}

const ART_META := &"vesper_art"

# Built once per kind and owned here; instances are duplicates.
var _templates: Dictionary = {}


func make_ship(kind: ShipKind) -> Node3D:
	if not ART_SCRIPTS.has(kind):
		push_error("models.gd: unknown ship kind %s" % str(kind))
		return null
	var script = ART_SCRIPTS[kind]
	if not _templates.has(kind):
		_templates[kind] = script.build()
	var ship: Node3D = (_templates[kind] as Node3D).duplicate()
	var art: ShipArt = script.new(ship)
	if not art.bind_errors.is_empty():
		push_error("models.gd: cannot bind %s: %s" % [ShipKind.find_key(kind), "; ".join(art.bind_errors)])
		ship.free()
		return null
	ship.set_meta(ART_META, art)
	return ship


# The art record of a ship made by make_ship, or null for any other node.
func art_of(ship: Node3D) -> ShipArt:
	if ship == null or not ship.has_meta(ART_META):
		return null
	return ship.get_meta(ART_META) as ShipArt


# Snaps a ship's remembered animation state to a fresh run. Without it, the smoothed evolution
# value survives a restart and the new run opens with the ship still evolved.
func reset_ship(ship: Node3D, evolved: bool) -> void:
	var art := _require_art(ship, "reset_ship")
	if art != null:
		art.reset(evolved)


func animate_ship(ship: Node3D, throttle: float, evolved: bool, time: float) -> void:
	var art := _require_art(ship, "animate_ship")
	if art != null:
		art.animate(throttle, evolved, time)


func _require_art(ship: Node3D, caller: String) -> ShipArt:
	var art := art_of(ship)
	if art == null:
		push_error("models.gd: %s needs a ship from make_ship, got %s" % [caller, str(ship)])
	return art


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for t in _templates.values():
			(t as Node).free()
		_templates.clear()
