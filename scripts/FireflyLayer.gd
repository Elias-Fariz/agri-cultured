extends Node2D


func set_night_active(active: bool) -> void:
	for child in get_children():
		if child.has_method("set_night_active"):
			child.set_night_active(active)
