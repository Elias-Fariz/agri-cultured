extends Area2D

@export var energy_gain: int = 1
@export var rest_interval: float = 8.0

var _is_resting: bool = false
var _rest_session_id: int = 0

var _player: Node = null


func get_interact_prompt(player: Node) -> String:
	# Remember the player that is interacting with this bench.
	if player != null:
		_player = player

	if _is_resting:
		return "E: Get Up"

	if (
		TimeManager != null
		and TimeManager.has_method("is_midnight_grace_active")
		and TimeManager.is_midnight_grace_active()
	):
		return "E: Sit"

	if GameState.energy >= GameState.max_energy:
		return "E: Sit"

	return "E: Rest"


func get_interact_priority() -> int:
	return 40


func interact() -> void:
	# Pressing E again while resting means:
	# "I'm done sitting."
	if _is_resting:
		_stop_resting()
		return

	_start_resting()


func _start_resting() -> void:
	if _is_resting:
		return

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")

	if _player == null:
		push_warning("Bench: Could not find player.")
		return

	_is_resting = true
	_rest_session_id += 1

	var session_id := _rest_session_id

	# ---------------------------------------------------------
	# Freeze movement WITHOUT globally locking gameplay.
	# ---------------------------------------------------------
	#
	# This keeps:
	# - the camera alive
	# - the interaction system alive
	# - E available so the player can stand up again
	#
	# while stopping normal CharacterBody movement.
	# ---------------------------------------------------------
	
	if _player.has_method("start_resting"):
		_player.start_resting()

	if QuestEvents != null \
	and QuestEvents.has_signal("toast_requested"):
		if (
			TimeManager != null
			and TimeManager.has_method("is_midnight_grace_active")
			and TimeManager.is_midnight_grace_active()
		):
			QuestEvents.toast_requested.emit(
				"The valley is quiet now.",
				"info",
				2.5
			)
		else:
			QuestEvents.toast_requested.emit(
				"You take a quiet moment to rest...",
				"info",
				2.5
			)

	_rest_loop(session_id)


func _rest_loop(session_id: int) -> void:
	while _is_resting and session_id == _rest_session_id:
		await get_tree().create_timer(
			max(0.1, rest_interval)
		).timeout

		# The player may have stood up while the timer
		# was still counting.
		if not _is_resting:
			return

		if session_id != _rest_session_id:
			return

		# -----------------------------------------------------
		# Midnight Grace
		# -----------------------------------------------------
		# Sitting is still allowed because it's cozy.
		# It simply cannot restore working Energy after midnight.
		# -----------------------------------------------------
		if (
			TimeManager != null
			and TimeManager.has_method("is_midnight_grace_active")
			and TimeManager.is_midnight_grace_active()
		):
			continue

		if GameState.energy >= GameState.max_energy:
			continue

		var before := GameState.energy

		GameState.energy = min(
			GameState.max_energy,
			GameState.energy + max(0, energy_gain)
		)

		if GameState.energy > 0:
			GameState.exhausted = false

		var restored := GameState.energy - before

		if restored > 0:
			if QuestEvents != null \
			and QuestEvents.has_signal("toast_requested"):
				QuestEvents.toast_requested.emit(
					"+" + str(restored) + " Energy",
					"success",
					2.0
				)


func _stop_resting() -> void:
	if not _is_resting:
		return

	_is_resting = false

	# Invalidates any timer loop that may still be waiting.
	_rest_session_id += 1

	if _player != null and is_instance_valid(_player):
		if _player.has_method("stop_resting"):
			_player.stop_resting()

	_player = null

	if QuestEvents != null \
	and QuestEvents.has_signal("toast_requested"):
		QuestEvents.toast_requested.emit(
			"You get back on your feet.",
			"info",
			1.5
		)
