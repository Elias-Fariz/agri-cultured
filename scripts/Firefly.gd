extends Node2D

@export var drift_radius: float = 24.0
@export var move_duration_min: float = 1.8
@export var move_duration_max: float = 4.0

@export var blink_duration_min: float = 0.5
@export var blink_duration_max: float = 1.4

@export var min_alpha: float = 0.15
@export var max_alpha: float = 0.85

@onready var glow_sprite: Sprite2D = $GlowSprite
@onready var light: PointLight2D = $Light

var _origin: Vector2
var _alive: bool = true


var _base_light_energy: float


func _ready() -> void:
	_origin = position
	_base_light_energy = light.energy

	var start_alpha := randf_range(
		min_alpha,
		max_alpha
	)

	glow_sprite.modulate.a = start_alpha
	light.energy = _base_light_energy * start_alpha

	_drift_loop()
	_blink_loop()


func _exit_tree() -> void:
	_alive = false


func _drift_loop() -> void:
	while _alive:
		var target := _origin + Vector2(
			randf_range(-drift_radius, drift_radius),
			randf_range(-drift_radius, drift_radius)
		)

		var duration := randf_range(
			move_duration_min,
			move_duration_max
		)

		var tween := create_tween()

		tween.set_trans(
			Tween.TRANS_SINE
		)
		tween.set_ease(
			Tween.EASE_IN_OUT
		)

		tween.tween_property(
			self,
			"position",
			target,
			duration
		)

		await tween.finished


func _blink_loop() -> void:
	while _alive:
		var target_alpha := randf_range(
			min_alpha,
			max_alpha
		)

		var duration := randf_range(
			blink_duration_min,
			blink_duration_max
		)

		var tween := create_tween()

		tween.set_trans(
			Tween.TRANS_SINE
		)
		tween.set_ease(
			Tween.EASE_IN_OUT
		)

		tween.parallel().tween_property(
			glow_sprite,
			"modulate:a",
			target_alpha,
			duration
		)

		tween.parallel().tween_property(
			light,
			"energy",
			_base_light_energy * target_alpha,
			duration
		)

		await tween.finished
