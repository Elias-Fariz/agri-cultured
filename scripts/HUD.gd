extends BaseOverlay

@onready var time_label: Label = $TopRightPanel/VBoxContainer/TimeLabel
@onready var day_label: Label = $TopRightPanel/VBoxContainer/DayLabel
@onready var energy_label: Label = $TopRightPanel/VBoxContainer/EnergyLabel

@onready var panel := $TopRightPanel
@onready var warning_label: Label = $TopRightPanel/VBoxContainer/WarningLabel

@export var low_energy_threshold_ratio: float = 0.2

@onready var tool_label: Label = $TopRightPanel/VBoxContainer/ToolLabel
@onready var money_label: Label = $TopRightPanel/VBoxContainer/MoneyLabel

# NEW (safe): calendar label (won’t crash if you haven’t added it yet)
@onready var calendar_label: Label = get_node_or_null("TopRightPanel/VBoxContainer/CalendarLabel") as Label

@onready var buffs_label: Label = get_node_or_null("TopRightPanel/VBoxContainer/BuffsLabel") as Label


func _ready() -> void:
	super._ready()
	_refresh()

	TimeManager.time_changed.connect(func(_m): _refresh())
	TimeManager.day_changed.connect(func(_d): _refresh())

	# CalendarSystem is optional: only hook if it exists
	if CalendarSystem != null:
		if CalendarSystem.has_signal("calendar_changed"):
			CalendarSystem.calendar_changed.connect(_refresh)
		if CalendarSystem.has_signal("season_changed"):
			CalendarSystem.season_changed.connect(func(_s): _refresh())

	_update_money_label(MoneySystem.current_money)
	MoneySystem.money_changed.connect(_update_money_label)


func _process(_delta: float) -> void:
	# Simple approach: update every frame so it always reflects energy changes
	var midnight_grace := false

	if (
		TimeManager != null
		and TimeManager.has_method("is_midnight_grace_active")
	):
		midnight_grace = TimeManager.is_midnight_grace_active()


	if midnight_grace:
		energy_label.text = "Energy: %d/%d • Resting Hours" % [
			GameState.energy,
			GameState.max_energy
		]
	else:
		energy_label.text = "Energy: %d/%d" % [
			GameState.energy,
			GameState.max_energy
		]


	tool_label.text = "Tool: %s" % GameState.get_tool_name()

	var ratio := 0.0
	if GameState.max_energy > 0:
		ratio = float(GameState.energy) / float(GameState.max_energy)

	if midnight_grace:
		warning_label.text = "MIDNIGHT GRACE"
		warning_label.visible = true

	elif ratio <= low_energy_threshold_ratio and GameState.energy > 0:
		warning_label.text = "LOW ENERGY"
		warning_label.visible = true

	elif GameState.energy <= 0:
		warning_label.text = "EXHAUSTED"
		warning_label.visible = true

	else:
		warning_label.visible = false
		
	_update_buffs_label()


func _update_money_label(amount: int) -> void:
	money_label.text = "Gold: %d" % amount


func _refresh() -> void:
	time_label.text = TimeManager.get_time_string()
	day_label.text = "Day %d" % TimeManager.day

	# NEW: calendar display (season/week/day-of-week)
	if calendar_label != null:
		if CalendarSystem != null and CalendarSystem.has_method("get_calendar_string_short"):
			# Example: "Sunwake • W2 • Thu"
			calendar_label.text = CalendarSystem.get_calendar_string_short()
		else:
			calendar_label.text = ""


func _enable_ui_on_play(node: CanvasItem) -> void:
	if Engine.is_editor_hint():
		node.visible = false
	else:
		node.visible = true

func _update_buffs_label() -> void:
	if buffs_label == null:
		return

	if GameState == null or not GameState.has_method("get_active_food_buff_display_lines"):
		buffs_label.visible = false
		return

	var lines: Array[String] = GameState.get_active_food_buff_display_lines()

	if lines.is_empty():
		buffs_label.text = ""
		buffs_label.visible = false
		return

	buffs_label.visible = true
	buffs_label.text = "Buffs:\n" + "\n".join(lines)
