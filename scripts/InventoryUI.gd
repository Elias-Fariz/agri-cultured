# res://ui/InventoryUI.gd
extends BaseOverlay

@onready var panel: Panel = $Panel

@onready var backpack_root: Control = (
	$Panel/BackpackRoot
)

@onready var backpack_texture: TextureRect = (
	$Panel/BackpackRoot/BackpackTexture
)

@onready var inventory_content: VBoxContainer = (
	$Panel/BackpackRoot/VBoxContainer
)

@onready var grid: GridContainer = (
	$Panel/BackpackRoot/VBoxContainer/Scroll/Grid
)

@onready var backpack_animation: AnimationPlayer = (
	$Panel/AnimationPlayer
)

@onready var transition_blocker: Control = (
	$Panel/TransitionBlocker
)

@onready var controls_hint: Label = (
	$Panel/BackpackRoot/ControlsHint
)

@export var slot_count: int = 30            # ✅ change this later anytime
@export var columns: int = 4               # Grid width
@export var slot_scene: PackedScene = preload("res://ui/InventorySlot.tscn")

var _slots: Array[InventorySlot] = []

var _selected_slot_index: int = -1
var _selected_item_id: String = ""

# Stability guards.
var _using_item: bool = false
@export var use_item_cooldown: float = 0.12
@export var use_item_delay_after_open: float = 0.10
var _use_item_cooldown_left: float = 0.0
var _use_item_delay_after_open_left: float = 0.0

var _slot_group := ButtonGroup.new()

# ---------------------------------------------------------
# Illustrated backpack presentation
# ---------------------------------------------------------

@export_group("Backpack Animation")

@export var backpack_open_texture: Texture2D
@export var backpack_closed_texture: Texture2D

@export var slide_duration: float = 0.20
@export var content_fade_duration: float = 0.12

@export var slide_extra_distance: float = 40.0

var _transition_active: bool = false

func _ready() -> void:
	super._ready()

	if Engine.is_editor_hint():
		return

	_slot_group.allow_unpress = true

	_build_slots()
	_refresh_from_gamestate()

	# Prepare the illustrated backpack.
	transition_blocker.hide()

	inventory_content.modulate.a = 1.0
	inventory_content.show()

	backpack_root.position = Vector2.ZERO

	if backpack_open_texture != null:
		backpack_texture.texture = backpack_open_texture

func _process(delta: float) -> void:
	_use_item_cooldown_left = max(0.0, _use_item_cooldown_left - delta)
	_use_item_delay_after_open_left = max(0.0, _use_item_delay_after_open_left - delta)

func _play_zip_animation(animation_name: String) -> void:
	if not backpack_animation.has_animation(animation_name):
		push_warning(
			"InventoryUI: Missing animation " + animation_name
		)

		# Safe fallback if an animation is missing.
		if animation_name == "zip_open":
			if backpack_open_texture != null:
				backpack_texture.texture = backpack_open_texture
		else:
			if backpack_closed_texture != null:
				backpack_texture.texture = backpack_closed_texture

		return

	backpack_animation.play(animation_name)

	await backpack_animation.animation_finished

func _get_hidden_backpack_position() -> Vector2:
	return Vector2(
		0.0,
		panel.size.y + slide_extra_distance
	)

func show_ui() -> void:
	if _transition_active:
		return

	if is_open():
		return

	_transition_active = true

	# Prepare the backpack before revealing the overlay.
	backpack_animation.stop()

	if backpack_closed_texture != null:
		backpack_texture.texture = backpack_closed_texture

	inventory_content.modulate.a = 0.0
	inventory_content.hide()
	
	controls_hint.modulate.a = 0.0
	controls_hint.hide()

	backpack_root.position = _get_hidden_backpack_position()

	# Acquire the normal gameplay and time locks.
	super.show_overlay()

	transition_blocker.show()
	transition_blocker.grab_focus()

	_refresh_from_gamestate()
	_clear_selection()

	# 1. Slide the backpack into view.
	var slide_in := create_tween()

	slide_in.tween_property(
		backpack_root,
		"position",
		Vector2.ZERO,
		slide_duration
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	await slide_in.finished

	# 2. Unzip the backpack.
	await _play_zip_animation("zip_open")

	# 3. Reveal the inventory.
	inventory_content.modulate.a = 0.0
	inventory_content.show()

	controls_hint.modulate.a = 0.0
	controls_hint.show()

	var fade_in := create_tween()
	fade_in.set_parallel(true)

	fade_in.tween_property(
		inventory_content,
		"modulate:a",
		1.0,
		content_fade_duration
	)

	fade_in.tween_property(
		controls_hint,
		"modulate:a",
		1.0,
		content_fade_duration
	)

	await fade_in.finished

	# 4. The backpack is ready to use.
	_use_item_delay_after_open_left = use_item_delay_after_open

	transition_blocker.release_focus()
	transition_blocker.hide()

	_transition_active = false

	_debug_inventory_layout()

func hide_ui() -> void:
	if _transition_active:
		return

	if not is_open():
		return

	_transition_active = true

	transition_blocker.show()
	transition_blocker.grab_focus()

	# 1. Fade away the inventory items.
	var fade_out := create_tween()
	fade_out.set_parallel(true)

	fade_out.tween_property(
		inventory_content,
		"modulate:a",
		0.0,
		content_fade_duration
	)

	fade_out.tween_property(
		controls_hint,
		"modulate:a",
		0.0,
		content_fade_duration
	)

	await fade_out.finished

	inventory_content.hide()
	controls_hint.hide()

	_clear_selection()

	# 2. Zip the backpack closed.
	await _play_zip_animation("zip_close")

	# 3. Lower the backpack out of view.
	var slide_out := create_tween()

	slide_out.tween_property(
		backpack_root,
		"position",
		_get_hidden_backpack_position(),
		slide_duration
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	await slide_out.finished

	# 4. Release gameplay and time control.
	transition_blocker.release_focus()
	transition_blocker.hide()

	super.hide_overlay()

	_transition_active = false

func toggle_ui() -> void:
	if _transition_active:
		return

	if panel.visible:
		hide_ui()
	else:
		show_ui()

func _input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return

	if not _transition_active:
		return

	if (
		event.is_action_pressed("open_inventory")
		or event.is_action_pressed("ui_cancel")
		or event.is_action_pressed("ui_accept")
		or event.is_action_pressed("interact")
	):
		get_viewport().set_input_as_handled()

func is_open() -> bool:
	return panel.visible

func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if not is_open():
		return
	if _transition_active:
		return
	# Inventory should close with T or Esc.
	if event.is_action_pressed("open_inventory") or event.is_action_pressed("ui_cancel"):
		hide_ui()
		get_viewport().set_input_as_handled()
		return

	# Space / Interact consumes selected item.
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("interact"):
		_try_use_selected()
		get_viewport().set_input_as_handled()
		return

func _build_slots() -> void:
	# Configure columns
	grid.columns = max(1, columns)

	# Clear existing children (if any)
	for c in grid.get_children():
		c.queue_free()
	_slots.clear()

	# Build slot instances
	for i in range(slot_count):
		var s := slot_scene.instantiate() as InventorySlot
		grid.add_child(s)
		s.slot_index = i
		s.toggle_mode = true
		s.focus_mode = Control.FOCUS_ALL
		s.toggled.connect(_on_slot_toggled.bind(i))
		s.button_group = _slot_group
		s.toggle_mode = true
		s.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE  # important in Godot 4
		_slots.append(s)

	# Default select first slot
	_selected_slot_index = -1
	_selected_item_id = ""

func _refresh_from_gamestate() -> void:
	# Convert GameState.inventory (Dictionary item_id -> qty) into a stable list
	var inv: Dictionary = GameState.inventory

	var ids: Array[String] = []
	for k in inv.keys():
		var id := String(k)
		var qty := int(inv[k])
		if id != "" and qty > 0:
			ids.append(id)
	ids.sort() # stable ordering

	# Fill slots
	for i in range(_slots.size()):
		var slot := _slots[i]
		if i < ids.size():
			var id := ids[i]
			var qty := int(inv.get(id, 0))
			var tex := _get_item_icon(id)
			slot.set_item(id, qty, tex)
		else:
			slot.clear_item()

	# Restore selection
	_restore_selection()

func _on_slot_pressed(i: int) -> void:
	if i < 0 or i >= _slots.size():
		return
	if _slots[i].item_id == "" or _slots[i].qty <= 0:
		# ✅ don’t select empties
		return

	_select_slot(i)

func _select_slot(i: int) -> void:
	if i < 0 or i >= _slots.size():
		return

	for j in range(_slots.size()):
		if j != i:
			_slots[j].button_pressed = false
			_slots[j].refresh_visuals() # ✅ immediate unhighlight

	_slots[i].button_pressed = true
	_slots[i].refresh_visuals()      # ✅ immediate highlight

	_selected_slot_index = i
	_selected_item_id = _slots[i].item_id

func _restore_selection() -> void:
	# If we had an item selected, try to re-select it
	if _selected_item_id != "":
		for i in range(_slots.size()):
			if _slots[i].item_id == _selected_item_id:
				_select_slot(i)
				return

	# Otherwise select first non-empty slot, else none
	for i in range(_slots.size()):
		if _slots[i].item_id != "":
			_select_slot(i)
			return

	_selected_slot_index = -1
	_selected_item_id = ""

func _try_use_selected() -> void:
	if _transition_active or not is_open():
		return
	
	if GameState != null and GameState.has_method("can_use_items_now"):
		if not GameState.can_use_items_now():
			return
	
	if _using_item:
		return
		
	if _use_item_delay_after_open_left > 0.0:
		return

	if _use_item_cooldown_left > 0.0:
		return

	_using_item = true
	_use_item_cooldown_left = use_item_cooldown

	# If nothing selected, pick the first item.
	if _selected_item_id == "":
		_restore_selection()
		if _selected_item_id == "":
			_using_item = false
			return

	var item_to_use := _selected_item_id

	# Attempt to consume/eat through existing GameState logic.
	var used := false
	if GameState != null and GameState.has_method("consume_item"):
		used = GameState.consume_item(item_to_use)

	if used:
		_refresh_from_gamestate()

	# Release on next frame so UI refresh and button state can settle.
	await get_tree().process_frame
	_using_item = false

func _get_item_icon(item_id: String) -> Texture2D:
	if ItemDb != null and ItemDb.has_method("get_item"):
		var data = ItemDb.get_item(item_id)
		if data != null:
			# ItemData.icon is exactly what we want
			var tex: Variant = data.icon
			if tex is Texture2D:
				return tex
	return null

func _on_slot_toggled(pressed: bool, index: int) -> void:
	if not pressed:
		return

	if index < 0 or index >= _slots.size():
		return

	var slot := _slots[index]

	# ✅ Block empty slots from being selected — and keep NOTHING selected
	if slot.item_id == "" or slot.qty <= 0:
		# Untoggle the clicked empty slot immediately
		slot.button_pressed = false
		if slot.has_method("refresh_visuals"):
			slot.refresh_visuals()

		# Clear selection state
		_selected_slot_index = -1
		_selected_item_id = ""

		# Also clear any other toggles (just to be extra safe)
		for s in _slots:
			if s.button_pressed:
				s.button_pressed = false
				if s.has_method("refresh_visuals"):
					s.refresh_visuals()

		return

	# ✅ Valid selection
	_selected_slot_index = index
	_selected_item_id = slot.item_id

func _clear_selection() -> void:
	_selected_slot_index = -1
	_selected_item_id = ""

	for s in _slots:
		s.button_pressed = false
		if s.has_method("refresh_visuals"):
			s.refresh_visuals()

func _debug_inventory_layout() -> void:
	await get_tree().process_frame

	var scroll: ScrollContainer = $Panel/BackpackRoot/VBoxContainer/Scroll

	print("--- Inventory Layout ---")

	print("Panel size: ", panel.size)
	print("BackpackRoot size: ", backpack_root.size)

	print("Content size: ", inventory_content.size)
	print("Content minimum: ",
		inventory_content.get_combined_minimum_size()
	)

	print("Scroll size: ", scroll.size)
	print("Scroll minimum: ",
		scroll.get_combined_minimum_size()
	)

	print("Grid size: ", grid.size)
	print("Grid minimum: ",
		grid.get_combined_minimum_size()
	)

	print("Grid columns: ", grid.columns)

	if not _slots.is_empty():
		print("Slot size: ", _slots[0].size)
		print("Slot minimum: ",
			_slots[0].get_combined_minimum_size()
		)
