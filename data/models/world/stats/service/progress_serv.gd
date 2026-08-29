class_name ProgressService
extends RefCounted

const PROGRESS_PATH: String = "res://data/models/world/stats/player_progress.json"
const XP_BASE: float = 20.0
const XP_EXPONENT: float = 1.5
const MAX_LEVEL: int = 100
const POINTS_PER_LEVEL: int = 5
const SPELL_UNLOCK_INTERVAL: int = 5
const STAT_SOFT_CAP: int = 40
const POINT_COST_ABOVE_CAP: int = 2
const HERO_STATS_DIR: String = "res://data/models/world/stats/hero/"
const STAT_KEYS: Array[String] = ["vitality", "strength", "agility", "intelligence", "wisdom"]

var progress: PartyProgressResource = PartyProgressResource.new()


static func class_spell_unlock_level(index: int) -> int:
	return maxi(0, index) * SPELL_UNLOCK_INTERVAL


static func is_class_spell_unlocked(index: int, level: int) -> bool:
	return maxi(level, 0) >= class_spell_unlock_level(index)


static func unlocked_class_spells(class_spells: Array, level: int) -> Array[SpellResource]:
	var out: Array[SpellResource] = []
	for i: int in range(class_spells.size()):
		var spell: SpellResource = class_spells[i] as SpellResource
		if spell == null:
			continue
		if is_class_spell_unlocked(i, level):
			out.append(spell)
	return out


static func xp_to_next(level: int) -> int:
	if level >= MAX_LEVEL:
		return 0
	return maxi(1, int(floor(XP_BASE * pow(float(level + 1), XP_EXPONENT))))


static func stat_point_cost(current_total: int) -> int:
	return POINT_COST_ABOVE_CAP if current_total >= STAT_SOFT_CAP else 1


static func spent_points_for_stat(kit_value: int, allocated: int) -> int:
	var a: int = maxi(0, allocated)
	var cheap: int = maxi(0, STAT_SOFT_CAP - maxi(0, kit_value))
	var ones: int = mini(a, cheap)
	return ones + (a - ones) * POINT_COST_ABOVE_CAP


static func kit_stat(hero_id: String, stat_key: String) -> int:
	var id: String = hero_id.strip_edges().to_lower()
	if id == "" or not STAT_KEYS.has(stat_key):
		return 0
	var path: String = HERO_STATS_DIR + id + ".tres"
	if not ResourceLoader.exists(path):
		return 0
	var kit: StatsResource = load(path) as StatsResource
	if kit == null:
		return 0
	return maxi(0, int(kit.get(stat_key)))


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
	apply_dict(parsed)
	return progress


func to_dict() -> Dictionary:
	var heroes_out: Dictionary = {}
	for hero_id: String in progress.heroes.keys():
		heroes_out[hero_id] = _normalize_entry(progress.heroes[hero_id])
	return { "heroes": heroes_out }


func apply_dict(data: Dictionary) -> void:
	progress = PartyProgressResource.new()
	var heroes: Variant = data.get("heroes", {})
	if heroes is Dictionary:
		for hero_id: String in heroes.keys():
			var entry: Variant = heroes[hero_id]
			if entry is Dictionary:
				progress.heroes[hero_id] = _normalize_entry(entry)


func apply_new_game() -> void:
	progress = PartyProgressResource.new()
	progress.heroes["knight"] = {
		"level": 45,
		"xp": 0,
		"stats": {
			"vitality": 90,
			"strength": 90,
			"agility": 0,
			"intelligence": 0,
			"wisdom": 45,
		},
	}
	save()


func save() -> void:
	var data: Dictionary = to_dict()
	var write_path: String = PROGRESS_PATH
	if write_path.begins_with("res://"):
		write_path = ProjectSettings.globalize_path(write_path)
	var file: FileAccess = FileAccess.open(write_path, FileAccess.WRITE)
	if not file:
		push_error("ProgressService: could not write progress to %s" % write_path)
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
		spent += spent_points_for_stat(kit_stat(hero_id, key), int(allocated.get(key, 0)))
	return maxi(0, earned - spent)


func get_stat_point_cost(hero_id: String, stat_key: String) -> int:
	if not STAT_KEYS.has(stat_key):
		return 1
	var current: int = kit_stat(hero_id, stat_key) + int(get_allocated(hero_id).get(stat_key, 0))
	return stat_point_cost(current)


func spend_stat_point(hero_id: String, stat_key: String) -> bool:
	var extras: Dictionary = empty_allocated()
	if not STAT_KEYS.has(stat_key):
		return false
	extras[stat_key] = 1
	return apply_stat_spends(hero_id, extras)


func apply_stat_spends(hero_id: String, extras: Dictionary) -> bool:
	var id: String = hero_id.strip_edges().to_lower()
	if id == "":
		return false
	var remaining: int = get_unspent_points(id)
	var entry: Dictionary = _normalize_entry(_entry(id))
	var allocated: Dictionary = _allocated(entry)
	var any: bool = false
	for key: String in STAT_KEYS:
		var n: int = maxi(0, int(extras.get(key, 0)))
		for _i: int in range(n):
			var current: int = kit_stat(id, key) + int(allocated.get(key, 0))
			var cost: int = stat_point_cost(current)
			if remaining < cost:
				break
			allocated[key] = int(allocated.get(key, 0)) + 1
			remaining -= cost
			any = true
	if not any:
		return false
	entry["stats"] = allocated
	progress.heroes[id] = entry
	save()
	return true


func set_hero_progress(hero_id: String, level: int, xp: int = 0, allocated: Dictionary = {}) -> void:
	var id: String = hero_id.strip_edges().to_lower()
	if id == "":
		return
	var stats: Dictionary = empty_allocated()
	for key: String in STAT_KEYS:
		stats[key] = maxi(0, int(allocated.get(key, 0)))
	progress.heroes[id] = {
		"level": clampi(level, 0, MAX_LEVEL),
		"xp": maxi(0, xp),
		"stats": stats,
	}
	save()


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
