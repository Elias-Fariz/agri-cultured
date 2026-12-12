extends Node
class_name ItemDB

# Folder where all ItemData .tres files live
const ITEM_FOLDER := "res://data/items"

# id -> ItemData
var items: Dictionary = {}

func _ready() -> void:
	load_items_from_folder()

func load_items_from_folder() -> void:
	items.clear()

	var file_names := ResourceLoader.list_directory(ITEM_FOLDER)

	if file_names.is_empty():
		push_warning(
			"ItemDB: No resources found in folder: %s"
			% ITEM_FOLDER
		)
		return

	for file_name in file_names:
		# ResourceLoader.list_directory() marks folders
		# with a trailing slash.
		if file_name.ends_with("/"):
			continue

		var extension := file_name.get_extension().to_lower()

		if extension not in ["tres", "res"]:
			continue

		var path := ITEM_FOLDER.path_join(file_name)

		var res := ResourceLoader.load(path)

		if res == null:
			push_warning(
				"ItemDB: Failed to load resource: %s"
				% path
			)
			continue

		if res is ItemData:
			var data := res as ItemData

			if data.id.strip_edges() == "":
				push_warning(
					"ItemDB: ItemData at %s has empty id."
					% path
				)

			elif items.has(data.id):
				push_warning(
					"ItemDB: Duplicate item id '%s' found at %s."
					% [data.id, path]
				)

			else:
				items[data.id] = data

		else:
			push_warning(
				"ItemDB: Resource at %s is not ItemData."
				% path
			)

	print(
		"[ItemDB] Loaded %d items: %s"
		% [items.size(), str(items.keys())]
	)

# --- Existing API (keep) ---
func get_item(id: String) -> ItemData:
	return items.get(id, null)

# --- NEW: Alias API (for scripts that call "get_item_data") ---
func get_item_data(id: String) -> ItemData:
	return get_item(id)

# --- NEW: Convenience (returns tags safely) ---
func get_tags(id: String) -> Array[String]:
	var d := get_item(id)
	if d == null:
		return []
	return d.tags

func get_sell_price(id: String) -> int:
	var d := get_item(id)
	return 0 if d == null else d.sell_price

func is_shippable(id: String) -> bool:
	var d := get_item(id)
	return false if d == null else d.shippable
