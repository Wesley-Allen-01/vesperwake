extends SceneTree
# Launched in a separate process by combat_test.gd. Only the game should exit 1.
const Boss = preload("res://gameplay/boss.gd")

func _initialize() -> void:
	Boss.stages.clear()
	root.add_child(load("res://main.tscn").instantiate())
