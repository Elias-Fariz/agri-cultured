extends Node2D

@export var firefly_scene: PackedScene

@export var firefly_count: int = 6
@export var spawn_size: Vector2 = Vector2(160, 100)

@export var active_at_night: bool = true

var _active: bool = false
var _fireflies: Array[Node2D] = []


func _ready() -> void:
	set_night_active(false)


func set_night_active(active: bool) -> void:
	if _active == active:
		return

	_active = active

	if _active:
		_spawn_fireflies()
	else:
		_clear_fireflies()


func _spawn_fireflies() -> void:
	if firefly_scene == null:
		push_warning(
			"FireflyZone: firefly_scene is missing."
		)
		return

	_clear_fireflies()

	var half := spawn_size * 0.5

	for i in range(firefly_count):
		var instance := firefly_scene.instantiate()
		var firefly := instance as Node2D

		if firefly == null:
			instance.free()
			continue

		# Set the position BEFORE adding the firefly
		# to the scene tree.
		firefly.position = Vector2(
			randf_range(-half.x, half.x),
			randf_range(-half.y, half.y)
		)

		add_child(firefly)

		_fireflies.append(firefly)

func _clear_fireflies() -> void:
	for firefly in _fireflies:
		if firefly != null \
		and is_instance_valid(firefly):
			firefly.queue_free()

	_fireflies.clear()
