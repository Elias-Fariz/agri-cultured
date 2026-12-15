extends Control

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var forward_button: Button = $ForwardButton
@onready var back_button: Button = $BackButton

var _is_animating: bool = false


func _ready() -> void:
	forward_button.pressed.connect(_flip_forward)
	back_button.pressed.connect(_flip_backward)


func _flip_forward() -> void:
	await _play_flip("flip_forward")


func _flip_backward() -> void:
	await _play_flip("flip_backward")


func _play_flip(animation_name: String) -> void:
	if _is_animating:
		return

	_is_animating = true

	forward_button.disabled = true
	back_button.disabled = true

	animation_player.play(animation_name)
	await animation_player.animation_finished

	forward_button.disabled = false
	back_button.disabled = false

	_is_animating = false
