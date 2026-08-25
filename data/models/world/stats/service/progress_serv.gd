class_name ProgressService
extends RefCounted

const PROGRESS_PATH: String = "res://data/models/world/stats/player_progress.json"
const XP_BASE: float = 20.0
const XP_EXPONENT: float = 1.5
const MAX_LEVEL: int = 100
const POINTS_PER_LEVEL: int = 5
const STAT_KEYS: Array[String] = ["vitality", "strength", "agility", "intelligence", "wisdom"]

var progress: PartyProgressResource = PartyProgressResource.new()


static func xp_to_next(level: int) -> int:
	if level >= MAX_LEVEL:
		return 0
	return maxi(1, int(floor(XP_BASE * pow(float(level + 1), XP_EXPONENT))))


static func empty_allocated() -> Dictionary:
	return {
		"vitality": 0,
		"strength": 0,
		"agility": 0,
		"intelligence": 0,
		"wisdom": 0,
	}


func load_or_default() -> PartyProgressResource:
	progress = PartyProgressResource.new()
	if not FileAccess.file_exists(PROGRESS_PATH):
		save()
		return progress
	var file: FileAccess = FileAccess.open(PROGRESS_PATH, FileAccess.READ)
	if not file:
		push_error("ProgressService: could not open %s" % PROGRESS_PATH)
		return progress
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		push_warning("ProgressService: progress JSON is malformed — starting empty")
		return progress
	var heroes: Variant = parsed.get("heroes", {})
	if heroes is Dictionary:
		for hero_id: String in heroes.keys():
			var entry: Variant = heroes[hero_id]
			if not entry is Dictionary:
				continue
			progress.heroes[hero_id] = _normalize_entry(entry)
	return progress


func save() -> void:
	var heroes_out: Dictionary = {}
	for hero_id: String in progress.heroes.keys():
		heroes_out[hero_id] = _normalize_entry(progress.heroes[hero_id])
	var data: Dictionary = { "heroes": heroes_out }
	var path: String = PROGRESS_PATH
	if path.begins_with("res://"):
		path = ProjectSettings.globalize_path(path)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if not file:
		push_error("ProgressService: could not write progress to %s" % path)
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()


func get_level(hero_id: String) -> int:
	return int(_entry(hero_id).get("level", 0))


func get_xp(hero_id: String) -> int:
	return int(_entry(hero_id).get("xp", 0))


func get_allocated(hero_id: String) -> Dictionary:
	return _allocated(_entry(hero_id))


func get_unspent_points(hero_id: String) -> int:
	var earned: int = get_level(hero_id) * POINTS_PER_LEVEL
	var spent: int = 0
	var allocated: Dictionary = get_allocated(hero_id)
	for key: String in STAT_KEYS:
		spent += int(allocated.get(key, 0))
	return maxi(0, earned - spent)


func spend_stat_point(hero_id: String, stat_key: String) -> bool:
	var id: String = hero_id.strip_edges().to_lower()
	if id == "" or not STAT_KEYS.has(stat_key):
		return false
	if get_unspent_points(id) <= 0:
		return false
	var entry: Dictionary = _normalize_entry(_entry(id))
	var allocated: Dictionary = _allocated(entry)
	allocated[stat_key] = int(allocated.get(stat_key, 0)) + 1
	entry["stats"] = allocated
	progress.heroes[id] = entry
	save()
	return true


func apply_to_stats(hero_id: String, stats: Stats) -> void:
	if hero_id.strip_edges() == "":
		return
	stats.level = get_level(hero_id)
	var allocated: Dictionary = get_allocated(hero_id)
	stats.vitality += int(allocated.get("vitality", 0))
	stats.strength += int(allocated.get("strength", 0))
	stats.agility += int(allocated.get("agility", 0))
	stats.intelligence += int(allocated.get("intelligence", 0))
	stats.wisdom += int(allocated.get("wisdom", 0))


func add_xp(hero_id: String, amount: int) -> Dictionary:
	var id: String = hero_id.strip_edges().to_lower()
	var level_before: int = get_level(id)
	var xp_before: int = get_xp(id)
	if id == "" or amount <= 0:
		return {
			"hero_id": id,
			"xp_gained": 0,
			"level_before": level_before,
			"level_after": level_before,
			"xp_after": xp_before,
			"xp_to_next": xp_to_next(level_before),
		}
	var entry: Dictionary = _normalize_entry(_entry(id))
	var level: int = int(entry.get("level", 0))
	var xp: int = int(entry.get("xp", 0)) + amount
	while level < MAX_LEVEL:
		var needed: int = xp_to_next(level)
		if xp < needed:
			break
		xp -= needed
		level += 1
	if level >= MAX_LEVEL:
		level = MAX_LEVEL
		xp = 0
	entry["level"] = level
	entry["xp"] = xp
	progress.heroes[id] = entry
	save()
	return {
		"hero_id": id,
		"xp_gained": amount,
		"level_before": level_before,
		"level_after": level,
		"xp_after": xp,
		"xp_to_next": xp_to_next(level),
	}


func _entry(hero_id: String) -> Dictionary:
	var id: String = hero_id.strip_edges().to_lower()
	if id == "" or not progress.heroes.has(id):
		return { "level": 0, "xp": 0, "stats": empty_allocated() }
	return progress.heroes[id]


func _normalize_entry(entry: Dictionary) -> Dictionary:
	return {
		"level": clampi(int(entry.get("level", 0)), 0, MAX_LEVEL),
		"xp": maxi(0, int(entry.get("xp", 0))),
		"stats": _allocated(entry),
	}


func _allocated(entry: Dictionary) -> Dictionary:
	var raw: Variant = entry.get("stats", {})
	var allocated: Dictionary = empty_allocated()
	if raw is Dictionary:
		for key: String in STAT_KEYS:
			allocated[key] = maxi(0, int(raw.get(key, 0)))
	return allocated
