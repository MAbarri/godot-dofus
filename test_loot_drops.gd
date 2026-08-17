extends SceneTree

func _initialize() -> void:
	var ok := true

	var potion: ItemResource = load("res://data/models/world/items/health_potion.tres")
	var sword: ItemResource = load("res://data/models/world/items/iron_sword.tres")
	if potion == null or sword == null:
		printerr("FAIL: could not load test items")
		quit(1)
		return

	var empty: StatsResource = StatsResource.new()
	if not empty.roll_loot().is_empty():
		printerr("FAIL: empty loot table should drop nothing")
		ok = false
	else:
		print("OK  empty loot table")

	var always: StatsResource = StatsResource.new()
	always.loot_items = [potion]
	always.loot_chances = [100.0]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1
	for i: int in 20:
		var drops: Array[ItemResource] = always.roll_loot(rng)
		if drops.size() != 1 or drops[0] != potion:
			printerr("FAIL: 100% chance did not drop")
			ok = false
			break
	if ok:
		print("OK  100% chance always drops")

	var never: StatsResource = StatsResource.new()
	never.loot_items = [potion]
	never.loot_chances = [0.0]
	rng.seed = 2
	for i: int in 20:
		if not never.roll_loot(rng).is_empty():
			printerr("FAIL: 0% chance dropped an item")
			ok = false
			break
	if ok:
		print("OK  0% chance never drops")

	var both: StatsResource = StatsResource.new()
	both.loot_items = [potion, sword]
	both.loot_chances = [100.0, 0.0]
	rng.seed = 3
	var mixed: Array[ItemResource] = both.roll_loot(rng)
	if mixed.size() != 1 or mixed[0] != potion:
		printerr("FAIL: independent rolls — expected only the 100% item")
		ok = false
	else:
		print("OK  independent rolls")

	var skeleton: StatsResource = load("res://data/models/world/stats/mob/skeleton.tres")
	if skeleton == null:
		printerr("FAIL: could not load skeleton.tres")
		ok = false
	elif skeleton.loot_items.size() != 2 or skeleton.loot_chances.size() != 2:
		printerr("FAIL: skeleton loot table size mismatch")
		ok = false
	elif skeleton.loot_items[0] == null or skeleton.loot_items[1] == null:
		printerr("FAIL: skeleton loot items failed to resolve")
		ok = false
	else:
		print("OK  skeleton.tres loot_items=", skeleton.loot_items.size(), " chances=", skeleton.loot_chances)

	var archer: StatsResource = load("res://data/models/world/stats/hero/archer.tres")
	if archer == null:
		printerr("FAIL: could not load archer.tres")
		ok = false
	elif not archer.loot_items.is_empty():
		printerr("FAIL: hero should have no loot table")
		ok = false
	else:
		print("OK  hero has no drops")

	if ok:
		print("\nAll loot drop tests PASSED")
		quit(0)
	else:
		printerr("\nSome loot drop tests FAILED")
		quit(1)
