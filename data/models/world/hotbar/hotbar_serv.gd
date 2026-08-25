class_name HotbarService
extends RefCounted

const SLOT_COUNT: int = 16
const DEFAULT_PATH: String = "res://data/models/world/hotbar/player_hotbars.json"

var layout: HotbarLayoutResource = HotbarLayoutResource.new()
var save_path: String


func _init(path: String = DEFAULT_PATH) -> void:
	save_path = path


func load_or_default() -> HotbarLayoutResource:
	layout = HotbarLayoutResource.new()
	if not FileAccess.file_exists(save_path):
		save()
		return layout
	var file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return layout
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary and parsed.has("heroes") and parsed["heroes"] is Dictionary:
		for hero_id: String in parsed["heroes"].keys():
			var raw_slots: Variant = parsed["heroes"][hero_id]
			if raw_slots is Array:
				layout.heroes[hero_id] = _normalize_slots(raw_slots)
	return layout


func save() -> void:
	var data: Dictionary = {"heroes": {}}
	for hero_id: String in layout.heroes.keys():
		data["heroes"][hero_id] = _normalize_slots(layout.heroes[hero_id])
	var path: String = save_path
	if path.begins_with("res://") or path.begins_with("user://"):
		path = ProjectSettings.globalize_path(path)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()


func ensure_default(hero_id: String, spells: Array, consumables: Array[ItemResource]) -> void:
	if layout.heroes.has(hero_id):
		layout.heroes[hero_id] = _normalize_slots(layout.heroes[hero_id])
		return
	var slots: Array = _empty_slots()
	var slot: int = 0
	for spell: SpellResource in spells:
		if spell == null or spell.resource_path == "" or slot >= SLOT_COUNT:
			continue
		slots[slot] = {"type": "spell", "path": spell.resource_path}
		slot += 1
	for item: ItemResource in consumables:
		if item == null or item.resource_path == "" or slot >= SLOT_COUNT:
			continue
		slots[slot] = {"type": "item", "path": item.resource_path}
		slot += 1
	layout.heroes[hero_id] = slots
	save()


func get_slots(hero_id: String) -> Array:
	if not layout.heroes.has(hero_id):
		layout.heroes[hero_id] = _empty_slots()
	return _normalize_slots(layout.heroes[hero_id])


func find_slot(hero_id: String, entry_type: String, resource_path: String) -> int:
	var slots: Array = get_slots(hero_id)
	for i: int in range(slots.size()):
		var entry: Dictionary = slots[i]
		if str(entry.get("type", "")) == entry_type and str(entry.get("path", "")) == resource_path:
			return i
	return -1


func toggle_entry(hero_id: String, entry_type: String, resource_path: String) -> bool:
	if resource_path == "":
		return false
	var slots: Array = get_slots(hero_id)
	var assigned: int = find_slot(hero_id, entry_type, resource_path)
	if assigned >= 0:
		slots[assigned] = {}
		layout.heroes[hero_id] = slots
		save()
		return true
	for i: int in range(slots.size()):
		if slots[i].is_empty():
			slots[i] = {"type": entry_type, "path": resource_path}
			layout.heroes[hero_id] = slots
			save()
			return true
	return false


func unassign_slot(hero_id: String, slot: int, expected_type: String = "") -> bool:
	var slots: Array = get_slots(hero_id)
	if slot < 0 or slot >= slots.size():
		return false
	var entry: Dictionary = slots[slot]
	if entry.is_empty() or (expected_type != "" and str(entry.get("type", "")) != expected_type):
		return false
	slots[slot] = {}
	layout.heroes[hero_id] = slots
	save()
	return true


func remove_unavailable_spells(hero_id: String, available_paths: Array[String]) -> bool:
	var slots: Array = get_slots(hero_id)
	var changed: bool = false
	for i: int in range(slots.size()):
		var entry: Dictionary = slots[i]
		if str(entry.get("type", "")) == "spell" and not available_paths.has(str(entry.get("path", ""))):
			slots[i] = {}
			changed = true
	if changed:
		layout.heroes[hero_id] = slots
		save()
	return changed


func _empty_slots() -> Array:
	var slots: Array = []
	for _i: int in range(SLOT_COUNT):
		slots.append({})
	return slots


func _normalize_slots(raw_slots: Array) -> Array:
	var slots: Array = _empty_slots()
	for i: int in range(mini(raw_slots.size(), SLOT_COUNT)):
		if raw_slots[i] is Dictionary:
			var entry: Dictionary = raw_slots[i]
			var entry_type: String = str(entry.get("type", ""))
			var resource_path: String = str(entry.get("path", ""))
			if (entry_type == "spell" or entry_type == "item") and resource_path != "":
				slots[i] = {"type": entry_type, "path": resource_path}
	return slots
