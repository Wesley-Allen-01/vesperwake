extends "res://ui/hud.gd"
# HUD subclass that counts speedline draws instead of drawing them.
var calls := 0

func _draw_speedlines(_cen: Vector2, _a: float) -> void:
	calls += 1
