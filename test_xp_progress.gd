extends SceneTree

func _initialize() -> void:
	var ok := true
	if ProgressService.xp_to_next(0) != 20:
		printerr("FAIL xp_to_next(0) got ", ProgressService.xp_to_next(0))
		ok = false
	else:
		print("OK  xp_to_next(0)=20")
	if ProgressService.xp_to_next(1) != 56:
		printerr("FAIL xp_to_next(1) got ", ProgressService.xp_to_next(1))
		ok = false
	else:
		print("OK  xp_to_next(1)=56")

	var svc: ProgressService = ProgressService.new()
	svc.progress = PartyProgressResource.new()
	var r1: Dictionary = svc.add_xp("archer", 10)
	if int(r1["level_after"]) != 0 or int(r1["xp_after"]) != 10:
		printerr("FAIL partial xp: ", r1)
		ok = false
	else:
		print("OK  +10 XP stays Lv 0")
	var r2: Dictionary = svc.add_xp("archer", 10)
	if int(r2["level_after"]) != 1 or int(r2["xp_after"]) != 0 or int(r2["level_before"]) != 0:
		printerr("FAIL level up: ", r2)
		ok = false
	else:
		print("OK  +10 more XP levels 0→1")
	var r3: Dictionary = svc.add_xp("chemist", 0)
	if int(r3["xp_gained"]) != 0 or int(r3["level_after"]) != 0:
		printerr("FAIL zero grant: ", r3)
		ok = false
	else:
		print("OK  0 XP grant is a no-op")

	if ProgressService.class_spell_unlock_level(0) != 0:
		printerr("FAIL unlock level 0")
		ok = false
	if ProgressService.class_spell_unlock_level(1) != 5:
		printerr("FAIL unlock level 1")
		ok = false
	if ProgressService.is_class_spell_unlocked(1, 4):
		printerr("FAIL spell 1 should be locked at lv 4")
		ok = false
	if not ProgressService.is_class_spell_unlocked(1, 5):
		printerr("FAIL spell 1 should unlock at lv 5")
		ok = false
	if not ProgressService.is_class_spell_unlocked(0, 0):
		printerr("FAIL spell 0 should be unlocked at lv 0")
		ok = false
	var kit: StatsResource = load("res://data/models/world/stats/hero/knight.tres")
	if kit == null or kit.spells.size() != 20:
		printerr("FAIL knight kit size")
		ok = false
	else:
		var unlocked: Array[SpellResource] = ProgressService.unlocked_class_spells(kit.spells, 7)
		if unlocked.size() != 2:
			printerr("FAIL unlocked count at lv 7 ", unlocked.size())
			ok = false
		else:
			print("OK  spell unlock every 5 levels")

	var skel: StatsResource = load("res://data/models/world/stats/mob/skeleton.tres")
	if skel == null or skel.xp_reward != 12:
		printerr("FAIL skeleton xp_reward")
		ok = false
	else:
		print("OK  skeleton xp_reward=", skel.xp_reward)

	if ProgressService.stat_point_cost(39) != 1 or ProgressService.stat_point_cost(40) != 2:
		printerr("FAIL stat_point_cost")
		ok = false
	else:
		print("OK  stat cost 1 until 40, then 2")
	if ProgressService.spent_points_for_stat(0, 40) != 40:
		printerr("FAIL spent 40 from 0 kit")
		ok = false
	if ProgressService.spent_points_for_stat(0, 41) != 42:
		printerr("FAIL spent 41 from 0 kit")
		ok = false
	if ProgressService.spent_points_for_stat(12, 28) != 28:
		printerr("FAIL spent 28 with kit 12")
		ok = false
	if ProgressService.spent_points_for_stat(12, 29) != 30:
		printerr("FAIL spent 29 with kit 12")
		ok = false
	else:
		print("OK  spent points soft cap")
	var pts: ProgressService = ProgressService.new()
	pts.progress = PartyProgressResource.new()
	pts.progress.heroes["knight"] = {
		"level": 10,
		"xp": 0,
		"stats": ProgressService.empty_allocated(),
	}
	if pts.get_unspent_points("knight") != 50:
		printerr("FAIL unspent lv10 ", pts.get_unspent_points("knight"))
		ok = false
	else:
		print("OK  lv10 unspent 50")
	if pts.get_stat_point_cost("knight", "vitality") != 1:
		printerr("FAIL knight vit cost before cap")
		ok = false
	var alloc: Dictionary = ProgressService.empty_allocated()
	alloc["vitality"] = 28
	pts.progress.heroes["knight"]["stats"] = alloc
	if pts.get_stat_point_cost("knight", "vitality") != 2:
		printerr("FAIL knight vit cost at cap")
		ok = false
	if pts.get_unspent_points("knight") != 22:
		printerr("FAIL unspent after 28 vit ", pts.get_unspent_points("knight"))
		ok = false
	else:
		print("OK  knight kit 12 + 28 alloc hits 40")

	if ok:
		print("\nAll XP progress tests PASSED")
		quit(0)
	else:
		printerr("\nSome XP progress tests FAILED")
		quit(1)
