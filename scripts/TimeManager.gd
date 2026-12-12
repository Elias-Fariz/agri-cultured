extends Node

signal time_changed(minutes: int)
signal day_changed(day: int)

signal midnight_grace_started
signal midnight_grace_ended

@export var minutes_per_day: int = 24 * 60
@export var start_minutes: int = 18 * 60  # 6:00 AM
@export var minutes_per_real_second: float = 10.0  # tune later, 1 originally

@export var morning_start_minutes: int = 6 * 60

var running: bool = true

var day: int = 1
var minutes_float: float = start_minutes
var minutes: int = start_minutes

enum TimeBlock { MORNING, DAY, EVENING, NIGHT }

@export var morning_start_hour: int = 6
@export var day_start_hour: int = 10
@export var evening_start_hour: int = 18
@export var night_start_hour: int = 22

@export var passout_hour: int = 0                # 12 AM
@export var enable_passout: bool = true

var _did_passout_today: bool = false

# NEW: Timeless zone support (pause time, keep gameplay)
var _timeless_lock_count: int = 0
var _time_was_running_before_timeless: bool = true

# Modal/system pause locks.
# These are separate from pause_time() so overlapping overlays/cutscenes
# cannot accidentally resume time while another system still needs it paused.
var _pause_lock_count: int = 0

@export_category("Midnight Grace")

# Alpha 03 experiment.
# When enabled, reaching midnight freezes the clock but keeps gameplay active.
# Turn this OFF to restore the old automatic-passout behavior.
@export var enable_midnight_grace: bool = true

# 24:00 = midnight in the unwrapped internal clock.
@export var midnight_grace_start_minutes: int = 24 * 60

var midnight_grace_active: bool = false

@export_category("Passout Rescue")

@export var ash_rescue_enabled: bool = true
@export var ash_rescue_cutscene_id: String = "ash_first_passout_rescue"
@export var ash_rescue_scene_path: String = "res://tscn/Connector.tscn"

# For now, skip Ash rescue in these scenes.
# You can remove "Farm" temporarily while testing if needed.
@export var ash_rescue_skip_scene_names: Array[String] = [
	"House",
	"Farm"
]


func _ready() -> void:
	# Bootstrap: let listeners (HUD, quests, etc.) know the initial day.
	emit_signal("day_changed", day)
	emit_signal("time_changed", minutes)


func _process(delta: float) -> void:
	if not running:
		return
	advance_time(delta * minutes_per_real_second)


func advance_time(delta_minutes: float) -> void:
	# Midnight Grace owns the clock until the player sleeps.
	if midnight_grace_active:
		return

	minutes_float += delta_minutes
	var new_minutes := int(minutes_float)

	# ---------------------------------------------------------
	# Alpha 03: Midnight Grace
	# ---------------------------------------------------------
	# IMPORTANT:
	# Check this BEFORE the old passout check.
	#
	# That means:
	# - Grace ON  -> midnight becomes Midnight Grace.
	# - Grace OFF -> the old passout system still works.
	# ---------------------------------------------------------
	if (
		enable_midnight_grace
		and new_minutes >= midnight_grace_start_minutes
	):
		_enter_midnight_grace()
		return

	# Old passout system stays completely intact.
	if (
		enable_passout
		and not _did_passout_today
		and new_minutes >= _passout_cutoff_minutes()
	):
		_did_passout_today = true
		_trigger_passout()
		return

	# Only emit when visible time changes.
	var display_minutes := new_minutes % minutes_per_day

	if display_minutes != minutes:
		minutes = display_minutes
		emit_signal("time_changed", minutes)


func start_new_day() -> void:
	var was_in_midnight_grace := midnight_grace_active
	midnight_grace_active = false

	if was_in_midnight_grace:
		midnight_grace_ended.emit()

	day += 1
	minutes_float = morning_start_minutes
	minutes = int(minutes_float)

	WeatherChange.roll_new_day_weather()
	# print("Weather today:", WeatherChange.get_weather_name())

	if GameState != null and GameState.has_method("process_animal_new_day"):
		GameState.process_animal_new_day()
	
	# Advance crops globally before scene-specific day_changed handlers run.
	# This lets Farm crops grow even if the Farm scene is not loaded.
	if GameState != null and GameState.has_method("process_crop_worlds_new_day"):
		GameState.process_crop_worlds_new_day()

	# Clear food buffs before day_changed is emitted.
	# This makes normal sleep and pass-out behave the same.
	if GameState != null and GameState.has_method("clear_daily_food_buffs"):
		GameState.clear_daily_food_buffs()

	emit_signal("day_changed", day)
	emit_signal("time_changed", minutes)

	# Always pay out shipping, regardless of scene
	GameState.shipping_payout_and_clear()
	_did_passout_today = false

	# ✅ NEW: daily gentle nudge
	if GuidanceNudger != null:
		GuidanceNudger.queue_daily_nudge()


func get_time_string() -> String:
	if midnight_grace_active:
		return "Midnight"

	var h := minutes / 60
	var m := minutes % 60

	return "%02d:%02d" % [h, m]


func pause_time() -> void:
	running = false


func resume_time() -> void:
	# A modal/system lock still owns the pause.
	if _pause_lock_count > 0:
		running = false
		return

	# Respect timeless zones.
	if _timeless_lock_count > 0:
		running = false
		return

	# Midnight Grace deliberately freezes world time
	# while still allowing normal gameplay.
	if midnight_grace_active:
		running = false
		return

	running = true


func set_paused(paused: bool) -> void:
	if paused:
		pause_time()
	else:
		resume_time()


# NEW: Pause time but do NOT lock gameplay. Great for Valley Heart serenity.
func enter_timeless_zone() -> void:
	_timeless_lock_count += 1
	if _timeless_lock_count == 1:
		_time_was_running_before_timeless = running
		pause_time()


func exit_timeless_zone() -> void:
	_timeless_lock_count = max(0, _timeless_lock_count - 1)
	if _timeless_lock_count == 0:
		# Restore time only if it was running before we entered timeless mode.
		if _time_was_running_before_timeless:
			resume_time()
		else:
			pause_time()


func is_timeless() -> bool:
	return _timeless_lock_count > 0


func get_time_block(minutes: int) -> int:
	var hour: int = int(minutes / 60)

	if hour >= morning_start_hour and hour < day_start_hour:
		return TimeBlock.MORNING
	if hour >= day_start_hour and hour < evening_start_hour:
		return TimeBlock.DAY
	if hour >= evening_start_hour and hour < night_start_hour:
		return TimeBlock.EVENING
	return TimeBlock.NIGHT


func get_time_block_key(minutes: int) -> String:
	match get_time_block(minutes):
		TimeBlock.MORNING: return "morning"
		TimeBlock.DAY: return "day"
		TimeBlock.EVENING: return "evening"
		_: return "night"


func _passout_cutoff_minutes() -> int:
	return (24 * 60) + (passout_hour * 60)  # e.g. 1440 + 120 = 1560


func _trigger_passout() -> void:
	# Run the passout sequence as a coroutine
	_passout_sequence()


func _passout_sequence() -> void:
	# Lock everything so the player can't move during the passout moment.
	if GameState != null and GameState.has_method("lock_gameplay"):
		GameState.lock_gameplay()

	pause_time()

	# Immediate warning before the screen fades.
	if QuestEvents != null and QuestEvents.has_signal("toast_requested"):
		QuestEvents.toast_requested.emit("You’re getting really sleepy…", "warning", 1.5)

	await get_tree().create_timer(1.2).timeout

	# Fade out into the passout transition.
	if FadeOverlay != null:
		await FadeOverlay.fade_out(0.45)

	var played_ash_rescue := false

	if _should_play_ash_rescue_passout():
		played_ash_rescue = true
		await _play_ash_rescue_from_black()

		# CutsceneDirector resumes time when it finishes,
		# but passout flow should keep time paused until summary continue.
		pause_time()

	# Process the new day while the screen is black.
	start_new_day()

	if GameState != null:
		# Cozy passout: no energy penalty.
		# Do NOT call GameState.apply_passout_penalty().

		GameState.today_tracking["pass_out"] = true
		GameState.today_tracking["energy_penalty"] = 0

		if GameState.has_method("queue_day_start_toast"):
			if played_ash_rescue:
				GameState.queue_day_start_toast(
					"You made it home safely.",
					"info",
					3.0
				)
			else:
				GameState.queue_day_start_toast(
					"You made it home before morning.",
					"info",
					3.0
				)

		# If Ash rescue played, the cutscene already loaded Connector.
		# We still want the next day to begin at the farm.
	await _warp_to_farm_after_passout_and_wait()
	
	# Keep time paused until summary continue.
	pause_time()
	
	# CutsceneDirector briefly blocks modal overlays after cutscenes.
	# Wait until that safety window ends before opening the end-of-day summary.
	if GameState != null and GameState.has_method("are_modal_overlays_temporarily_blocked"):
		while GameState.are_modal_overlays_temporarily_blocked():
			await get_tree().process_frame
	
	print("[Passout] modal blocked? ", GameState.are_modal_overlays_temporarily_blocked())
	print("[Passout] active modal = ", GameState.get_active_modal_overlay_id())
	print("[Passout] summary ui = ", get_tree().get_first_node_in_group("end_of_day_ui"))
	
	# Show the end-of-day summary.
	if GameState != null and GameState.has_method("request_end_of_day_summary"):
		GameState.request_end_of_day_summary()
	else:
		var summary_ui := get_tree().get_first_node_in_group("end_of_day_ui")
		if summary_ui != null and summary_ui.has_method("show_summary"):
			summary_ui.show_summary()
	
	# Let the deferred summary actually open before revealing the screen.
	for i in range(4):
		await get_tree().process_frame

	# Fade in to the summary screen.
	if FadeOverlay != null:
		await FadeOverlay.fade_in(0.20)

	# Do NOT unlock gameplay here.
	# EndOfDaySummaryUI handles unlock_gameplay() and resume_time()
	# when the player presses Continue.

func _flush_day_start_toasts_deferred() -> void:
	# Wait 1–2 frames so HUD/toast UI is in-tree after scene changes
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.flush_day_start_toasts()

func _should_play_ash_rescue_passout() -> bool:
	if not ash_rescue_enabled:
		return false

	if GameState == null:
		return false

	var cutscene_id := ash_rescue_cutscene_id.strip_edges()
	if cutscene_id == "":
		return false

	# Only once.
	if GameState.has_method("has_played_cutscene"):
		if GameState.has_played_cutscene(cutscene_id):
			return false

	# Optional scene skip rules.
	var scene := get_tree().current_scene
	if scene != null:
		var scene_name := String(scene.name)
		if ash_rescue_skip_scene_names.has(scene_name):
			return false

	return true

func _play_ash_rescue_from_black() -> void:
	var cutscene_id := ash_rescue_cutscene_id.strip_edges()
	var scene_path := ash_rescue_scene_path.strip_edges()

	if cutscene_id == "" or scene_path == "":
		return

	var tree := get_tree()
	if tree == null:
		return

	var err := tree.change_scene_to_file(scene_path)
	if err != OK:
		push_warning("TimeManager: failed to load Ash rescue scene: " + scene_path)
		return

	# Let the Connector scene, player, UI, and markers enter the tree.
	for i in range(6):
		await tree.process_frame

	if CutsceneDirector == null:
		push_warning("TimeManager: CutsceneDirector missing; cannot play Ash rescue.")
		return

	if CutsceneDirector.has_method("play_cutscene_from_black_keep_black"):
		CutsceneDirector.play_cutscene_from_black_keep_black(cutscene_id, true)
	elif CutsceneDirector.has_method("play_cutscene_from_black"):
		CutsceneDirector.play_cutscene_from_black(cutscene_id)
	else:
		CutsceneDirector.play_cutscene(cutscene_id)

	if CutsceneDirector.has_signal("cutscene_finished"):
		await CutsceneDirector.cutscene_finished
	else:
		await tree.create_timer(3.0).timeout

	# Passout flow owns the next reveal.
	# Stay black until the farm + summary are ready.
	if FadeOverlay != null:
		FadeOverlay.set_black()

	pause_time()

func _warp_to_farm_after_passout_and_wait() -> void:
	if GameState == null:
		return

	var scene_path := ""
	var spawn_tag := ""

	if "farm_scene_path" in GameState:
		scene_path = String(GameState.farm_scene_path).strip_edges()

	if "passout_spawn_tag" in GameState:
		spawn_tag = String(GameState.passout_spawn_tag).strip_edges()

	if scene_path == "":
		return

	GameState.pending_spawn_tag = spawn_tag

	var err := get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_warning("TimeManager: failed to warp to farm after passout: " + scene_path)
		return

	# Let the new Farm scene, spawn marker, HUD, and summary UI settle.
	for i in range(10):
		await get_tree().process_frame

func acquire_pause_lock() -> void:
	_pause_lock_count += 1
	running = false
	print("[TimePauseLock] ACQUIRE -> ", _pause_lock_count)


func release_pause_lock() -> void:
	_pause_lock_count = max(0, _pause_lock_count - 1)
	print("[TimePauseLock] RELEASE -> ", _pause_lock_count)

	if _pause_lock_count == 0:
		resume_time()


func has_pause_lock() -> bool:
	return _pause_lock_count > 0

func _enter_midnight_grace() -> void:
	if midnight_grace_active:
		return

	midnight_grace_active = true

	# Clamp exactly to midnight so we don't accidentally retain
	# 24:01, 24:02, etc. internally.
	minutes_float = float(midnight_grace_start_minutes)

	# Visible clock wraps midnight to 00:00.
	minutes = midnight_grace_start_minutes % minutes_per_day

	emit_signal("time_changed", minutes)
	midnight_grace_started.emit()

	# Stop the CLOCK, not gameplay.
	pause_time()

	print("[MidnightGrace] Midnight Grace has begun.")

func is_midnight_grace_active() -> bool:
	return midnight_grace_active
