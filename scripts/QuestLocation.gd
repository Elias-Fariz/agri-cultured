extends Area2D

@export var location_id: String = "farm"
@export var trigger_once_per_scene_entry: bool = false

# ---------------------------------------------------------
# Optional time-state conditions
# ---------------------------------------------------------

# If true, this trigger only fires during Midnight Grace.
@export var require_midnight_grace: bool = false

# Optional inverse condition for future use.
# Example: a daytime event that should never happen after midnight.
@export var block_during_midnight_grace: bool = false


var _triggered_this_scene_entry: bool = false


func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player"):
		return

	# ---------------------------------------------------------
	# Midnight Grace conditions
	# ---------------------------------------------------------

	var midnight_grace := false

	if (
		TimeManager != null
		and TimeManager.has_method("is_midnight_grace_active")
	):
		midnight_grace = bool(
			TimeManager.is_midnight_grace_active()
		)

	if require_midnight_grace and not midnight_grace:
		return

	if block_during_midnight_grace and midnight_grace:
		return

	# ---------------------------------------------------------
	# Existing once-per-entry behavior
	# ---------------------------------------------------------

	if (
		trigger_once_per_scene_entry
		and _triggered_this_scene_entry
	):
		return

	_triggered_this_scene_entry = true

	var id := location_id.strip_edges()

	if id == "":
		return

	QuestEvents.went_to.emit(id)
