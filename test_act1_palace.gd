extends SceneTree

func _init() -> void:
	var ok: bool = true
	var border: Vector2i = ExplorationMapLayouts.first_decoration_cell(Vector2i(-2, 0), "grave-border")
	if border != Vector2i(19, 2):
		printerr("FAIL grave-border cell %s" % border)
		ok = false
	var spawn: Vector2i = ExplorationMapLayouts.first_walkable_neighbor(Vector2i(-2, 0), border)
	if spawn != Vector2i(19, 3):
		printerr("FAIL grave spawn %s" % spawn)
		ok = false
	if not FileAccess.file_exists("res://data/models/world/story/palace_reversi.json"):
		printerr("FAIL missing palace_reversi.json")
		ok = false
	if not FileAccess.file_exists("res://data/models/world/story/graveyard_wake.json"):
		printerr("FAIL missing graveyard_wake.json")
		ok = false
	var knight: StatsResource = load("res://data/models/world/stats/hero/knight.tres")
	if knight == null or knight.max_health != 45 or knight.movement != 4 or knight.ap_max != 12:
		printerr("FAIL knight base stats")
		ok = false
	var scripts: Array[String] = [
		"res://data/main.gd",
		"res://data/modules/tactics/level/combat_level.gd",
		"res://data/modules/tactics/level/exploration_level.gd",
		"res://data/modules/ui/story/prelude_panel.gd",
		"res://data/models/world/stats/service/progress_serv.gd",
		"res://data/models/world/spells/spell_resolver.gd",
		"res://data/models/world/combat/participant/opponent_service/oppnt_serv.gd",
		"res://data/models/world/exploration/map_layouts.gd",
	]
	for path: String in scripts:
		if load(path) == null:
			printerr("FAIL parse ", path)
			ok = false
	if ok:
		print("PASS act1 palace helpers")
		quit(0)
	else:
		quit(1)
