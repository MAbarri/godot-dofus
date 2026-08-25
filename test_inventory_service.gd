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
	var armor: ItemResource = svc.get_equipped("knight", ItemResource.EquipSlot.CHESTPLATE)
	assert(armor != null and armor.item_name == "Leather Armor", "knight armor")
	print("OK  knight equipped: ", sword.item_name, " + ", armor.item_name)

	# Stat modifiers applied to Stats
	var knight_stats: StatsResource = load("res://data/models/world/stats/hero/knight.tres")
	var stats := Stats.new()
	stats.import_stats(knight_stats)
	var base_str := stats.strength
	svc.apply_equipment_to_stats("knight", stats)
	assert(stats.strength == base_str + 8, "strength +8")
	var expected_hp := CombatFormula.max_health_from(knight_stats.max_health + 20, stats.vitality)
	assert(stats.max_health == expected_hp, "max_health from vitality + armor")
	print("OK  stat modifiers  strength +8  max_health ", stats.max_health)

	# Consume + save/reload
	svc.consume(potion)
	assert(svc.get_quantity(potion) == 2, "qty after consume")
	var svc2 := InventoryService.new()
	svc2.load_or_default()
	assert(svc2.get_quantity(potion) == 2, "persisted qty")
	svc2.add_item(potion, 1)  # restore
	print("OK  consume + save/reload round-trip")

	# Equip/unequip swap round-trip: unequipping returns the item to the bag,
	# re-equipping consumes it back out. Net effect on disk is a no-op so this
	# test doesn't corrupt player_inventory.json for subsequent runs.
	var svc3 := InventoryService.new()
	svc3.load_or_default()
	assert(svc3.unequip("knight", ItemResource.EquipSlot.WEAPON), "unequip should succeed")
	assert(svc3.get_equipped("knight", ItemResource.EquipSlot.WEAPON) == null, "weapon slot now empty")
	assert(svc3.get_quantity(sword) == 1, "sword returned to bag")
	assert(svc3.get_bag_items().any(func(i: ItemResource) -> bool: return i.item_name == "Iron Sword"),
		"get_bag_items() should include the unequipped sword")
	assert(svc3.equip("knight", sword), "re-equip should succeed")
	assert(svc3.get_equipped("knight", ItemResource.EquipSlot.WEAPON) == sword, "weapon slot occupied again")
	assert(svc3.get_quantity(sword) == 0, "sword consumed from bag again")
	print("OK  equip/unequip swap round-trip (bag <-> slot)")

	# Equip should fail if the item isn't actually in the bag (e.g. already equipped
	# elsewhere, or never owned).
	assert(not svc3.equip("knight", sword), "equip should fail — sword not in bag")
	print("OK  equip() rejects items not present in the bag")

	# Bag capacity cap: has_room_for() should refuse a brand-new distinct stack once
	# MAX_BAG_STACKS is reached, but still allow topping up an existing stack.
	# (Manipulates an in-memory-only dict — never calls save() — so this never
	# touches player_inventory.json on disk.)
	var svc4 := InventoryService.new()
	svc4.inventory = PartyInventoryResource.new()
	for i: int in range(InventoryService.MAX_BAG_STACKS):
		svc4.inventory.party_bag["res://fake/item_%d.tres" % i] = 1
	assert(not svc4.has_room_for(potion), "bag should be full — no room for a new stack")
	svc4.inventory.party_bag[potion.resource_path] = 1
	assert(svc4.has_room_for(potion), "existing stack should still accept more")
	print("OK  bag capacity cap (%d stacks) enforced by has_room_for()" % InventoryService.MAX_BAG_STACKS)

	print("\nAll InventoryService tests PASSED")
	quit(0)
