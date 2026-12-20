extends RefCounted
## VESPERWAKE ship art entry point (original procedural art, no external assets).
##
## Contract:
##   var models = preload("res://art/models.gd").new()
##   var ship: Node3D = models.make_ship("player" | "enemy" | "boss" | "cockpit")
##   models.animate_ship(ship, throttle_0_to_1, evolved, time_seconds)   # every frame
##
## All ships: nose -Z, up +Y, centred. Hull lengths: player 10, enemy 8, boss 55.
## Cockpit: parent to the Camera3D at identity (near ~0.05, vertical FOV ~75).
## Optional per-ship metadata read by animate_ship:
##   "hurt"   float 0..1  damage flash (enemy, boss)
##   "unfurl" float 0..1  boss reveal; if absent the boss unfurls over 8 s
## Meshes and materials are built once per kind and shared by every instance;
## per-instance looks use shader instance uniforms, so swarms stay cheap.

const Player = preload("res://art/ships/player_ship.gd")
const Enemy = preload("res://art/ships/enemy_ship.gd")
const Boss = preload("res://art/ships/boss_ship.gd")
const Cockpit = preload("res://art/ships/cockpit.gd")

var _templates: Dictionary = {}


func make_ship(kind: String) -> Node3D:
	var k := kind.to_lower()
	if not _templates.has(k):
		var t: Node3D
		match k:
			"player":
				t = Player.build()
			"enemy":
				t = Enemy.build()
			"boss":
				t = Boss.build()
			"cockpit":
				t = Cockpit.build()
			_:
				push_error("models.gd: unknown ship kind '%s'" % kind)
				return Node3D.new()
		_templates[k] = t
	var tmpl: Node3D = _templates[k]
	var ship: Node3D = tmpl.duplicate()
	var art: Dictionary
	match k:
		"player":
			art = Player.bind(ship)
		"enemy":
			art = Enemy.bind(ship)
		"boss":
			art = Boss.bind(ship)
		"cockpit":
			art = Cockpit.bind(ship)
	ship.set_meta("vesper_art", art)
	return ship


# Snaps a ship's remembered animation state to a fresh run. Without it, the smoothed evolution
# value survives a restart and the new run opens with the ship still evolved.
func reset_ship(ship: Node3D, evolved: bool) -> void:
	if ship == null or not ship.has_meta("vesper_art"):
		return
	var art: Dictionary = ship.get_meta("vesper_art")
	art["ev"] = 1.0 if evolved else 0.0
	art.erase("thr")
	art.erase("t")


func animate_ship(ship: Node3D, throttle: float, evolved: bool, time: float) -> void:
	if ship == null or not ship.has_meta("vesper_art"):
		return
	var art: Dictionary = ship.get_meta("vesper_art")
	match String(art.get("kind", "")):
		"player":
			Player.animate(art, throttle, evolved, time)
		"enemy":
			Enemy.animate(ship, art, throttle, evolved, time)
		"boss":
			Boss.animate(ship, art, throttle, evolved, time)
		"cockpit":
			Cockpit.animate(art, throttle, evolved, time)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for t in _templates.values():
			if is_instance_valid(t):
				(t as Node).free()
		_templates.clear()
