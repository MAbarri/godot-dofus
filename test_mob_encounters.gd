extends SceneTree


func _initialize() -> void:
	var ok: bool = true
	var svc: MobEncounterService = MobEncounterService.new()
	var coords: Vector2i = Vector2i(-2, 0)
	ok = _expect(svc.has_pool(coords), "graveyard has pool") and ok
	ok = _expect(not svc.has_pool(Vector2i(0, 0)), "dock has no pool") and ok

	var map_data: Dictionary = {
		"mobs": [
			{"row": 1, "col": 1, "id": "mob_a", "roster": ["dummy"]},
			{"row": 2, "col": 2, "id": "mob_b", "roster": ["dummy"]},
			{"row": 3, "col": 3, "id": "mob_c", "roster": ["dummy"]},
			{"row": 4, "col": 4, "id": "mob_d", "roster": ["dummy"]},
			{"row": 5, "col": 5, "id": "mob_e", "roster": ["dummy"]},
		]
	}
	var active: Array = svc.get_active_mobs(coords, map_data, 1.0)
	ok = _expect(active.size() == 4, "max 4 teams") and ok
	for entry: Variant in active:
		var roster: Array = (entry as Dictionary).get("roster", [])
		ok = _expect(roster.size() >= 1 and roster.size() <= 8, "roster size") and ok
		for enemy: Variant in roster:
			ok = _expect(enemy is Dictionary, "roster dict") and ok
			var enemy_id: String = MobEncounterService.roster_entry_id(enemy)
			ok = _expect(enemy_id in MobEncounterService.REGION_POOLS[coords], "pool member") and ok
			var level: int = MobEncounterService.roster_entry_level(enemy, 0)
			ok = _expect(level >= 1 and level <= 10, "stored level") and ok

	var counts: Dictionary = {}
	for _i: int in 500:
		var size: int = svc._roll_team_size()
		counts[size] = int(counts.get(size, 0)) + 1
	ok = _expect(int(counts.get(3, 0)) + int(counts.get(4, 0)) + int(counts.get(5, 0)) > 250, "3-5 common") and ok
	ok = _expect(int(counts.get(1, 0)) + int(counts.get(2, 0)) + int(counts.get(8, 0)) < 80, "1/2/8 rare") and ok

	var first_id: String = str((active[0] as Dictionary).get("id", ""))
	svc.mark_defeated(coords, first_id, 10.0)
	var after: Array = svc.get_active_mobs(coords, map_data, 10.1)
	ok = _expect(after.size() == 3, "defeated hidden") and ok
	var mid: Array = svc.get_active_mobs(coords, map_data, 10.4)
	ok = _expect(mid.size() == 3, "still waiting") and ok
	var packed: Dictionary = svc.to_dict()
	var svc2: MobEncounterService = MobEncounterService.new()
	svc2.apply_dict(packed)
	ok = _expect(svc2.get_active_mobs(coords, map_data, 10.4).size() == 3, "persist defeat") and ok
	ok = _expect(svc2.get_active_mobs(coords, map_data, 10.5).size() == 4, "persist respawn") and ok
	var respawned: Array = svc.get_active_mobs(coords, map_data, 10.5)
	ok = _expect(respawned.size() == 4, "half-day respawn") and ok

	var persist_src: MobEncounterService = MobEncounterService.new()
	var persist_active: Array = persist_src.get_active_mobs(coords, map_data, 1.0)
	var persist_roster: Array = ((persist_active[0] as Dictionary).get("roster", []) as Array).duplicate(true)
	var persist_copy: MobEncounterService = MobEncounterService.new()
	persist_copy.apply_dict(persist_src.to_dict())
	var persist_loaded: Array = persist_copy.get_active_mobs(coords, map_data, 1.0)
	var loaded_roster: Array = (persist_loaded[0] as Dictionary).get("roster", [])
	ok = _expect(loaded_roster.size() == persist_roster.size(), "persist roster size") and ok
	if persist_roster.size() > 0 and loaded_roster.size() > 0:
		ok = _expect(
			MobEncounterService.roster_entry_id(persist_roster[0]) == MobEncounterService.roster_entry_id(loaded_roster[0])
			and MobEncounterService.roster_entry_level(persist_roster[0]) == MobEncounterService.roster_entry_level(loaded_roster[0]),
			"persist stored levels"
		) and ok

	if ok:
		print("All mob-encounter tests PASSED")
		quit(0)
	else:
		printerr("Some mob-encounter tests FAILED")
		quit(1)


func _expect(cond: bool, label: String) -> bool:
	if cond:
		return true
	printerr("FAIL %s" % label)
	return false
