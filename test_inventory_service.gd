extends SceneTree
## Regression test: InventoryService load/save/equip/consume round-trip.
## Run: timeout 30 <godot> --headless --path . --script test_inventory_service.gd

func _initialize() -> void:
	var svc := InventoryService.new()
	svc.load_or_default()

	# Party bag
	var potion: ItemResource = load("res://data/models/world/items/health_potion.tres")
	assert(svc.get_quantity(potion) == 3, "expected 3 potions")
	print("OK  party_bag health_potion ×3")

	# Equipment
	var sword: ItemResource = svc.get_equipped("knight", ItemResource.EquipSlot.WEAPON)
	assert(sword != null and sword.item_name == "Iron Sword", "knight weapon")
	var armor: ItemResource = svc.get_equipped("knight", ItemResource.EquipSlot.ARMOR)
	assert(armor != null and armor.item_name == "Leather Armor", "knight armor")
	print("OK  knight equipped: ", sword.item_name, " + ", armor.item_name)

	# Stat modifiers applied to Stats
	var knight_stats: StatsResource = load("res://data/models/world/stats/hero/knight.tres")
	var stats := Stats.new()
	stats.import_stats(knight_stats)
	var base_atk := stats.attack_power
	var base_hp  := stats.max_health
	svc.apply_equipment_to_stats("knight", stats)
	assert(stats.attack_power == base_atk + 8,  "attack_power +8")
	assert(stats.max_health   == base_hp  + 20, "max_health +20")
	print("OK  stat modifiers  attack_power +8  max_health +20")

	# Consume + save/reload
	svc.consume(potion)
	assert(svc.get_quantity(potion) == 2, "qty after consume")
	var svc2 := InventoryService.new()
	svc2.load_or_default()
	assert(svc2.get_quantity(potion) == 2, "persisted qty")
	svc2.add_item(potion, 1)  # restore
	print("OK  consume + save/reload round-trip")

	print("\nAll InventoryService tests PASSED")
	quit(0)
