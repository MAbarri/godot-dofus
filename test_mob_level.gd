extends SceneTree

const TEMP_MAP: String = "res://data/models/world/exploration/maps/77_77.json"


func _initialize() -> void:
	var ok: bool = true
	ok = _expect(MobLevel.normalize_range(50, 40) == Vector2i(40, 50), "swap min/max") and ok
	ok = _expect(MobLevel.normalize_range(0, 200) == Vector2i(1, 100), "clamp range") and ok
	ok = _expect(MobLevel.roll_level(7, 7) == 7, "roll equal bounds") and ok
	ok = _expect(MobLevel.scaled_copy(null, 10) == null, "null copy") and ok

	var soldier: StatsResource = load("res://data/models/world/stats/mob/kingsoldier.tres")
	ok = _expect(soldier != null, "load kingsoldier") and ok
	if soldier:
		var orig_hp: int = soldier.max_health
		var orig_vit: int = soldier.vitality
		var orig_str: int = soldier.strength
		var orig_wis: int = soldier.wisdom
		var orig_xp: int = soldier.xp_reward
		var orig_spells: int = soldier.spells.size()
		var lv1: StatsResource = MobLevel.scaled_copy(soldier, 1)
		ok = _expect(lv1 != soldier, "l1 is a copy") and ok
		ok = _expect(lv1.max_health == orig_hp, "l1 hp") and ok
		ok = _expect(lv1.vitality == orig_vit, "l1 vit") and ok
		ok = _expect(lv1.strength == orig_str, "l1 str") and ok
		ok = _expect(lv1.wisdom == orig_wis, "l1 wis") and ok
		ok = _expect(lv1.xp_reward == orig_xp, "l1 xp") and ok
		ok = _expect(lv1.spells.size() == 1, "l1 spell unlock") and ok
		ok = _expect(soldier.max_health == orig_hp, "base hp unchanged") and ok
		ok = _expect(soldier.spells.size() == orig_spells, "base spells unchanged") and ok
		var delta: int = 44
		var lv45: StatsResource = MobLevel.scaled_copy(soldier, 45)
		ok = _expect(lv45.level == 45, "l45 level") and ok
		ok = _expect(lv45.max_health == orig_hp, "l45 kit hp") and ok
		var lv45_stats := Stats.new()
		lv45_stats.import_stats(lv45)
		ok = _expect(lv45_stats.max_health == CombatFormula.max_health_from(orig_hp, lv45.vitality, 45), "l45 live hp") and ok
		lv45_stats.free()
		ok = _expect(lv45.vitality == orig_vit + 2 * delta, "l45 tank vit") and ok
		ok = _expect(lv45.strength == orig_str + 2 * delta, "l45 tank str") and ok
		ok = _expect(lv45.wisdom == orig_wis + 1 * delta, "l45 tank wis") and ok
		ok = _expect(lv45.agility == soldier.agility, "l45 tank agi") and ok
		ok = _expect(lv45.xp_reward == orig_xp * 45, "l45 xp") and ok
		ok = _expect(lv45.spells.size() == orig_spells, "l45 all soldier spells") and ok
		ok = _expect(soldier.max_health == orig_hp, "base hp after l45") and ok

	var archer: StatsResource = load("res://data/models/world/stats/mob/skeleton.tres")
	if archer:
		var flank: StatsResource = MobLevel.scaled_copy(archer, 45)
		ok = _expect(flank.max_health == archer.max_health, "flank kit hp") and ok
		ok = _expect(flank.agility == archer.agility + 88, "flank agi") and ok
		ok = _expect(flank.strength == archer.strength + 88, "flank str") and ok
		ok = _expect(flank.vitality == archer.vitality + 44, "flank vit") and ok
		ok = _expect(flank.xp_reward == archer.xp_reward * 45, "flank xp") and ok

	var knight: StatsResource = load("res://data/models/world/stats/hero/knight.tres")
	if knight:
		var kit_size: int = knight.spells.size()
		var scaled: StatsResource = MobLevel.scaled_copy(knight, 45)
		ok = _expect(scaled.spells.size() == 10, "knight 10 spells at 45") and ok
		ok = _expect(knight.spells.size() == kit_size, "knight kit untrimmed") and ok

	ok = _expect(ExplorationMapLayouts.get_level_range(Vector2i(2, 0)) == Vector2i(40, 50), "palace 40-50") and ok
	ok = _expect(ExplorationMapLayouts.get_level_range(Vector2i(88, 88)) == Vector2i(1, 1), "missing map") and ok

	var temp_abs: String = ProjectSettings.globalize_path(TEMP_MAP)
	var file: FileAccess = FileAccess.open(TEMP_MAP, FileAccess.WRITE)
	if file == null:
		printerr("FAIL write temp map")
		ok = false
	else:
		file.store_string(JSON.stringify({
			"coords": {"x": 77, "y": 77},
			"rows": 1,
			"cols": 1,
			"terrain": [[0]],
			"level_min": 50,
			"level_max": 40,
		}))
		file.close()
		ok = _expect(ExplorationMapLayouts.get_level_range(Vector2i(77, 77)) == Vector2i(40, 50), "temp swapped range") and ok
	if FileAccess.file_exists(TEMP_MAP):
		DirAccess.remove_absolute(temp_abs)

	if ok:
		print("\nAll MobLevel tests PASSED")
		quit(0)
	else:
		printerr("\nSome MobLevel tests FAILED")
		quit(1)


func _expect(value: bool, label: String) -> bool:
	if not value:
		printerr("FAIL ", label)
		return false
	print("OK  ", label)
	return true
