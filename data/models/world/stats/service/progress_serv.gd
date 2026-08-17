class_name ProgressService
extends RefCounted

const PROGRESS_PATH: String = "res://data/models/world/stats/player_progress.json"
const XP_BASE: float = 20.0
const XP_EXPONENT: float = 1.5
const MAX_LEVEL: int = 99

var progress: PartyProgressResource = PartyProgressResource.new()


static func xp_to_next(level: int) -> int:
	if level >= MAX_LEVEL:
		return 0
	return maxi(1, int(floor(XP_BASE * pow(float(level + 1), XP_EXPONENT))))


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
			progress.heroes[hero_id] = {
				"level": clampi(int(entry.get("level", 0)), 0, MAX_LEVEL),
				"xp": maxi(0, int(entry.get("xp", 0))),
			}
	return progress


func save() -> void:
	var heroes_out: Dictionary = {}
	for hero_id: String in progress.heroes.keys():
		var entry: Dictionary = progress.heroes[hero_id]
		heroes_out[hero_id] = {
			"level": int(entry.get("level", 0)),
			"xp": int(entry.get("xp", 0)),
		}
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


func apply_to_stats(hero_id: String, stats: Stats) -> void:
	if hero_id.strip_edges() == "":
		return
	stats.level = get_level(hero_id)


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
	var level: int = level_before
	var xp: int = xp_before + amount
	while level < MAX_LEVEL:
		var needed: int = xp_to_next(level)
		if xp < needed:
			break
		xp -= needed
		level += 1
	if level >= MAX_LEVEL:
		level = MAX_LEVEL
		xp = 0
	progress.heroes[id] = { "level": level, "xp": xp }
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
		return { "level": 0, "xp": 0 }
	return progress.heroes[id]
