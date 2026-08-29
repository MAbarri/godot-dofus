extends SceneTree

const TEST_PATH: String = "user://test_player_hotbars.json"


func _initialize() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	var spell: SpellResource = load("res://data/models/world/spells/knight_slash.tres")
	var other_spell: SpellResource = load("res://data/models/world/spells/cleric_heal.tres")
	var item: ItemResource = load("res://data/models/world/items/health_potion.tres")
	var service: HotbarService = HotbarService.new(TEST_PATH)
	service.load_or_default()
	service.ensure_default("knight", [spell], [item])
	service.ensure_default("cleric", [other_spell], [])
	var ok: bool = true
	ok = _expect(service.get_slots("knight").size() == HotbarService.SLOT_COUNT, "slot count") and ok
	ok = _expect(service.find_slot("knight", "spell", spell.resource_path) == 0, "default spell") and ok
	ok = _expect(service.find_slot("knight", "item", item.resource_path) == 1, "default item") and ok
	ok = _expect(service.find_slot("cleric", "spell", other_spell.resource_path) == 0, "per hero") and ok
	ok = _expect(service.toggle_entry("knight", "spell", spell.resource_path), "remove assigned") and ok
	ok = _expect(service.find_slot("knight", "spell", spell.resource_path) == -1, "removed spell") and ok
	ok = _expect(service.toggle_entry("knight", "spell", spell.resource_path), "assign next empty") and ok
	ok = _expect(service.find_slot("knight", "spell", spell.resource_path) == 0, "first empty slot") and ok
	ok = _expect(service.unassign_slot("knight", 1, "item"), "unassign slot") and ok
	ok = _expect(service.toggle_entry("knight", "spell", other_spell.resource_path), "assign other spell") and ok
	ok = _expect(service.find_slot("knight", "spell", other_spell.resource_path) == 1, "custom slot order") and ok
	var reloaded: HotbarService = HotbarService.new(TEST_PATH)
	reloaded.load_or_default()
	ok = _expect(reloaded.find_slot("knight", "spell", spell.resource_path) == 0, "save reload") and ok
	ok = _expect(reloaded.find_slot("knight", "item", item.resource_path) == -1, "saved empty slot") and ok
	ok = _expect(reloaded.find_slot("knight", "spell", other_spell.resource_path) == 1, "persisted custom order") and ok
	reloaded.ensure_default("knight", [spell], [item])
	ok = _expect(reloaded.find_slot("knight", "spell", other_spell.resource_path) == 1, "defaults do not overwrite") and ok
	reloaded.remove_unavailable_spells("knight", [])
	ok = _expect(reloaded.find_slot("knight", "spell", spell.resource_path) == -1, "prune unavailable") and ok
	ok = _expect(reloaded.fill_unlocked_spells("knight", [spell, other_spell]), "fill unlocked") and ok
	ok = _expect(reloaded.find_slot("knight", "spell", spell.resource_path) == 0, "fill first empty") and ok
	ok = _expect(reloaded.find_slot("knight", "spell", other_spell.resource_path) == 1, "fill next empty") and ok
	ok = _expect(not reloaded.fill_unlocked_spells("knight", [spell, other_spell]), "fill skips assigned") and ok
	var controls: TacticsControls = TacticsControls.new()
	if controls.get_node_or_null("%HUDBar") != null:
		var button: Button = controls._make_hotbar_button()
		ok = _expect(button.custom_minimum_size == TacticsControls.HOTBAR_SLOT_SIZE, "square hotbar button") and ok
		button.free()
	controls.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	quit(0 if ok else 1)


func _expect(value: bool, label: String) -> bool:
	if not value:
		printerr("FAIL ", label)
		return false
	print("OK  ", label)
	return true
