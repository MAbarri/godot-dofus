class_name RegionLoot
extends RefCounted

const LOOT_PATH: String = "res://data/models/world/items/region_loot.json"

static var _tables: Dictionary = {}
static var _coord_region: Dictionary = {}


static func region_for_coords(coords: Vector2i) -> String:
	_ensure_loaded()
	return str(_coord_region.get("%d_%d" % [coords.x, coords.y], ""))


static func roll_drops(coords: Vector2i, rng: RandomNumberGenerator, drop_mult: float = 1.0) -> Array[ItemResource]:
	_ensure_loaded()
	var region: String = region_for_coords(coords)
	var out: Array[ItemResource] = []
	if region == "":
		return out
	var table: Variant = _tables.get(region, [])
	if not (table is Array):
		return out
	for entry: Variant in table:
		if not (entry is Dictionary):
			continue
		var chance: float = float((entry as Dictionary).get("chance", 0.0)) * drop_mult
		if rng.randf() > chance:
			continue
		var path: String = str((entry as Dictionary).get("item", ""))
		if path == "" or not ResourceLoader.exists(path):
			continue
		var item: ItemResource = load(path) as ItemResource
		if item:
			out.append(item)
	return out


static func fils_for_kill(level: int) -> int:
	return 3 + maxi(1, level)


static func _ensure_loaded() -> void:
	if not _tables.is_empty():
		return
	_tables = {}
	_coord_region = {}
	if not FileAccess.file_exists(LOOT_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOOT_PATH))
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	var tables: Variant = data.get("tables", {})
	if tables is Dictionary:
		_tables = tables
	var coords: Variant = data.get("coords", {})
	if coords is Dictionary:
		_coord_region = coords
