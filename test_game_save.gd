extends SceneTree

const SAVE_PATH: String = "user://test_game_save.json"


func _initialize() -> void:
	var ok: bool = true
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var saver: GameSaveService = GameSaveService.new(SAVE_PATH)
	ok = _expect(not saver.exists(), "no save yet") and ok
	ok = _expect(saver.read_dict().is_empty(), "empty read") and ok
	ok = _expect(saver.write_dict({
		"map_x": 1,
		"map_y": 0,
		"spawn_row": 4,
		"spawn_col": 7,
		"world_unlocked": false,
		"progress": {"heroes": {"knight": {"level": 45, "xp": 0, "stats": {}}}},
	}), "write save") and ok
	ok = _expect(saver.exists(), "save exists") and ok
	var loaded: Dictionary = saver.read_dict()
	ok = _expect(int(loaded.get("version", 0)) == GameSaveService.VERSION, "version") and ok
	ok = _expect(int(loaded.get("map_x", -1)) == 1, "map_x") and ok
	ok = _expect(int(loaded.get("spawn_col", -1)) == 7, "spawn_col") and ok
	ok = _expect(bool(loaded.get("world_unlocked", true)) == false, "world locked") and ok
	var progress: ProgressService = ProgressService.new()
	var progress_data: Variant = loaded.get("progress", {})
	if progress_data is Dictionary:
		progress.apply_dict(progress_data)
	ok = _expect(progress.get_level("knight") == 45, "progress from save") and ok
	saver.delete()
	ok = _expect(not saver.exists(), "deleted") and ok

	var soldier: StatsResource = load("res://data/models/world/stats/mob/kingsoldier.tres")
	var orig_hp: int = soldier.max_health if soldier else 0
	var band: StatsResource = MobLevel.scaled_copy(soldier, 40)
	ok = _expect(band != null and band.level == 40, "war-band level 40") and ok
	ok = _expect(band != null and band.max_health == orig_hp, "war-band kit hp") and ok
	ok = _expect(soldier.max_health == orig_hp, "soldier kit unchanged") and ok

	var kit: StatsResource = load("res://data/models/world/stats/hero/knight.tres")
	ok = _expect(kit != null and ProgressService.unlocked_class_spells(kit.spells, 45).size() == 10, "knight 10 spells at 45") and ok

	var inv: InventoryService = InventoryService.new()
	inv.apply_dict({
		"party_bag": {"res://data/models/world/items/health_potion.tres": 5},
		"equipment": {"knight": {"0": "res://data/models/world/items/iron_sword.tres"}},
	})
	ok = _expect(inv.get_quantity(load("res://data/models/world/items/health_potion.tres")) == 5, "potion qty") and ok
	ok = _expect(inv.inventory.equipment.has("knight"), "knight equipped") and ok

	var hotbar: HotbarService = HotbarService.new("user://test_new_game_hotbar.json")
	hotbar.clear_all()
	hotbar.ensure_default("knight", ProgressService.unlocked_class_spells(kit.spells, 45), [])
	ok = _expect(hotbar.get_slots("knight").size() == HotbarService.SLOT_COUNT, "hotbar slots") and ok
	ok = _expect(hotbar.find_slot("knight", "spell", kit.spells[0].resource_path) == 0, "first unlocked spell") and ok
	ok = _expect(hotbar.find_slot("knight", "spell", kit.spells[9].resource_path) >= 0, "tenth unlocked spell") and ok
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_new_game_hotbar.json"))

	if ok:
		print("\nAll game save tests PASSED")
		quit(0)
	else:
		printerr("\nSome game save tests FAILED")
		quit(1)


func _expect(value: bool, label: String) -> bool:
	if not value:
		printerr("FAIL ", label)
		return false
	print("OK  ", label)
	return true
