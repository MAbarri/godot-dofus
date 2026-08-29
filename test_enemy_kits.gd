extends SceneTree

const IDS: PackedStringArray = [
	"bonely", "skelington", "rattleman", "femur_ferguson", "the_unfinished",
	"pocketus_maximus", "sir_robbin", "the_tax_collector", "two_blade_trevor", "greg_the_professional",
	"rage_rooster", "battle_cow", "the_sheepish_assassin", "murderous_goose", "war_pig",
	"rocky_balboa", "pebble", "boulder_dash", "granite_gobbler", "the_rock_bottom",
	"flexfin", "bass_armstrong", "tuna_turner", "squat_salmon", "the_codfather",
	"stump_fury", "branch_manager", "logan", "timber_rage", "the_lumber_grudge",
	"bob_the_builders_cousin", "hard_hat_harry", "foreman_baldric", "concrete_carl", "the_union_boss",
]


func _initialize() -> void:
	var ok: bool = true
	var kits: Dictionary = {}
	var owners: Dictionary = {}
	for id: String in IDS:
		var path: String = "res://data/models/world/stats/mob/%s.tres" % id
		var stats: StatsResource = load(path)
		if stats == null:
			printerr("FAIL load %s" % id)
			ok = false
			continue
		kits[id] = stats
		ok = _expect(stats.spells.size() == 5, "%s spell count" % id) and ok
		ok = _expect(stats.sprite != "" and ResourceLoader.exists(stats.sprite), "%s sprite" % id) and ok
		ok = _expect(_resists_match(id, stats), "%s resists" % id) and ok
		for spell: SpellResource in stats.spells:
			if spell == null:
				ok = _expect(false, "%s null spell" % id) and ok
				continue
			var key: String = spell.resource_path
			if not owners.has(key):
				owners[key] = PackedStringArray()
			var list: PackedStringArray = owners[key]
			list.append(id)
			owners[key] = list
	for id: String in kits:
		var stats: StatsResource = kits[id]
		var unique_count: int = 0
		for spell: SpellResource in stats.spells:
			if spell == null:
				continue
			var list: PackedStringArray = owners[spell.resource_path]
			if list.size() == 1:
				unique_count += 1
		ok = _expect(unique_count >= 2, "%s unique spells (%d)" % [id, unique_count]) and ok
	ok = _expect(kits.size() == 35, "35 kits") and ok
	if ok:
		print("All enemy-kit tests PASSED")
		quit(0)
	else:
		printerr("Some enemy-kit tests FAILED")
		quit(1)


func _resists_match(id: String, stats: StatsResource) -> bool:
	match id:
		"bonely", "skelington", "rattleman", "femur_ferguson", "the_unfinished":
			return is_equal_approx(stats.resist_physical, 40.0) and is_equal_approx(stats.resist_fire, 0.0) and is_equal_approx(stats.resist_water, 10.0)
		"pocketus_maximus", "sir_robbin", "the_tax_collector", "two_blade_trevor", "greg_the_professional":
			return is_equal_approx(stats.resist_air, 35.0) and is_equal_approx(stats.resist_physical, 15.0) and is_equal_approx(stats.resist_earth, 0.0)
		"rage_rooster", "battle_cow", "the_sheepish_assassin", "murderous_goose", "war_pig":
			return is_equal_approx(stats.resist_earth, 35.0) and is_equal_approx(stats.resist_air, 35.0) and is_equal_approx(stats.resist_fire, 0.0)
		"rocky_balboa", "pebble", "boulder_dash", "granite_gobbler", "the_rock_bottom":
			return is_equal_approx(stats.resist_earth, 50.0) and is_equal_approx(stats.resist_physical, 35.0) and is_equal_approx(stats.resist_water, 0.0)
		"flexfin", "bass_armstrong", "tuna_turner", "squat_salmon", "the_codfather":
			return is_equal_approx(stats.resist_water, 50.0) and is_equal_approx(stats.resist_physical, 15.0) and is_equal_approx(stats.resist_fire, 0.0) and is_equal_approx(stats.resist_air, 5.0)
		"stump_fury", "branch_manager", "logan", "timber_rage", "the_lumber_grudge":
			return is_equal_approx(stats.resist_earth, 40.0) and is_equal_approx(stats.resist_water, 25.0) and is_equal_approx(stats.resist_fire, 0.0)
		"bob_the_builders_cousin", "hard_hat_harry", "foreman_baldric", "concrete_carl", "the_union_boss":
			return is_equal_approx(stats.resist_physical, 30.0) and is_equal_approx(stats.resist_fire, 25.0) and is_equal_approx(stats.resist_water, 0.0)
		_:
			return false


func _expect(cond: bool, label: String) -> bool:
	if cond:
		return true
	printerr("FAIL %s" % label)
	return false
