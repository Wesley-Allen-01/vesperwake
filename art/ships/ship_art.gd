extends RefCounted
## Base of every ship's art record. A subclass owns the typed node references it binds from a
## built ship, the animation state it carries between frames, and its own animate().
##
## Binding fails loudly: every lookup goes through _find(), which records a bind error for a
## missing node or a node of the wrong class. The factory refuses to hand out a ship whose art
## has bind errors.

## One evolved attachment, authored once. The builder places it and the binder looks it up from
## the same record, so adding, removing or renaming one cannot leave the two out of step.
class Frond:
	var name: String
	var parent: String ## path of the parent below the ship root; empty for the root itself
	var position: Vector3
	var direction: Vector3
	var normal: Vector3
	var length: float
	var chord: float

	func _init(frond_name: String, parent_path: String, pos: Vector3, dir: Vector3, nrm: Vector3,
			frond_length: float, frond_chord: float) -> void:
		name = frond_name
		parent = parent_path
		position = pos
		direction = dir
		normal = nrm
		length = frond_length
		chord = frond_chord

	func path() -> String:
		return name if parent.is_empty() else parent + "/" + name


## A pivot that animation turns, with the mesh node it carries.
class Hinged:
	var pivot: Node3D
	var mesh: GeometryInstance3D

	func _init(pv: Node3D, mi: GeometryInstance3D) -> void:
		pivot = pv
		mesh = mi


const EVOLVE_RATE := 0.45 ## evolution moves this far per second toward its target

var model: Node3D
var bind_errors := PackedStringArray()
## Smoothed evolution, 0 (stock) to 1 (fully alien), and smoothed throttle. Animation state
## lives here, not in the node, so reset() can return a ship to a fresh run.
var ev := 0.0
var thr := 0.0

var _ev_seeded := false
var _has_frame := false
var _time := 0.0


func _init(ship: Node3D) -> void:
	model = ship


func animate(_throttle: float, _evolved: bool, _time_s: float) -> void:
	push_error("ship_art.gd: %s does not implement animate()" % get_script().resource_path)


# Snaps a ship's remembered animation state to a fresh run. Without it, the smoothed evolution
# survives a restart and the new run opens with the ship still evolved.
func reset(evolved: bool) -> void:
	ev = 1.0 if evolved else 0.0
	_ev_seeded = true
	_has_frame = false


# Advances the shared smoothing (throttle and evolution) and returns the clamped frame step.
func _smooth(throttle: float, evolved: bool, time_s: float, throttle_rate: float) -> float:
	if not _ev_seeded:
		ev = 1.0 if evolved else 0.0
		_ev_seeded = true
	var dt := clampf(time_s - _time, 0.0, 0.1) if _has_frame else 0.0
	var target := clampf(throttle, 0.0, 1.0)
	thr = lerpf(thr if _has_frame else target, target, 1.0 - exp(-dt * throttle_rate))
	ev = move_toward(ev, 1.0 if evolved else 0.0, dt * EVOLVE_RATE)
	_time = time_s
	_has_frame = true
	return dt


func _find(path: String, type: String) -> Node:
	var node := model.get_node_or_null(path)
	if node == null:
		bind_errors.append("missing node '%s'" % path)
		return null
	if not node.is_class(type):
		bind_errors.append("node '%s' is a %s, expected a %s" % [path, node.get_class(), type])
		return null
	return node


func _node3d(path: String) -> Node3D:
	return _find(path, "Node3D") as Node3D


func _geometry(path: String) -> GeometryInstance3D:
	return _find(path, "GeometryInstance3D") as GeometryInstance3D


func _mesh(path: String) -> MeshInstance3D:
	return _find(path, "MeshInstance3D") as MeshInstance3D


func _light(path: String) -> OmniLight3D:
	return _find(path, "OmniLight3D") as OmniLight3D


# A pivot and its "Mesh" child. Both are required.
func _hinged(path: String) -> Hinged:
	var pv := _node3d(path)
	var mi := _geometry(path + "/Mesh")
	return Hinged.new(pv, mi) if pv != null and mi != null else null


func _bind_fronds(fronds: Array[Frond]) -> Array[Hinged]:
	var bound: Array[Hinged] = []
	for frond in fronds:
		var part := _hinged(frond.path())
		if part != null:
			bound.append(part)
	return bound
