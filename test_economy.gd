extends SceneTree
## Economy, crafting, equip gates, and set bonuses.
## Uses an in-memory InventoryService subclass so player_inventory.json is never written.
## Run: timeout 30 <godot> --headless --path . --script test_economy.gd


class MemInv extends InventoryService:
	func save() -> void:
		pass


class FakeProgress extends ProgressService:
	var lvl: int = 1

	func get_level(_hero_id: String) -> int:
		return lvl

	func save() -> void:
		pass


func _mem_inv() -> MemInv:
	var svc := MemInv.new()
	svc.inventory = PartyInventoryResource.new()
	return svc


func _initialize() -> void:
	_test_fils()
	_test_buy_sell_quest()
	_test_craft_and_cap()
	_test_equip_min_level()
	_test_set_bonus()
	print("\nAll economy tests PASSED")
	quit(0)


func _test_fils() -> void:
	var svc := _mem_inv()
	assert(svc.get_fils() == 0, "fresh purse is 0")
	svc.add_fils(50)
	assert(svc.get_fils() == 50, "add_fils")
	assert(not svc.spend_fils(51), "cannot overspend")
	assert(svc.get_fils() == 50, "overspend leaves purse")
	assert(svc.spend_fils(20), "spend_fils")
	assert(svc.get_fils() == 30, "purse after spend")
	print("OK  Fils add/spend")


func _test_buy_sell_quest() -> void:
	var svc := _mem_inv()
	svc.inventory.fils = 200
	var potion: ItemResource = load("res://data/models/world/items/health_potion.tres")
	assert(EconomyService.buy(svc, potion, 1), "buy potion")
	assert(svc.get_quantity(potion) == 1, "potion in bag")
	assert(svc.get_fils() == 200 - potion.buy_price, "fils spent on buy")
	assert(EconomyService.sell(svc, potion, 1), "sell potion")
	assert(svc.get_quantity(potion) == 0, "potion sold")
	assert(svc.get_fils() == 200 - potion.buy_price + potion.sell_price, "fils after sell")

	var quest: ItemResource = (load("res://data/models/world/items/quest/sealed_letter.tres") as ItemResource).duplicate()
	quest.item_type = ItemResource.ItemType.QUEST
	quest.buy_price = 10
	quest.sell_price = 5
	svc.add_item(quest, 1)
	svc.inventory.fils = 100
	assert(not EconomyService.is_sellable(quest), "quest not sellable")
	assert(not EconomyService.sell(svc, quest, 1), "sell rejects quest")
	assert(svc.get_quantity(quest) == 1, "quest still in bag")
	assert(not EconomyService.buy(svc, quest, 1), "buy rejects quest")
	print("OK  buy/sell; quest rejected")


func _test_craft_and_cap() -> void:
	var svc := _mem_inv()
	svc.inventory.fils = 100
	var splinter: ItemResource = load("res://data/models/world/items/materials/bone_splinter.tres")
	var dust: ItemResource = load("res://data/models/world/items/materials/grave_dust.tres")
	var shard: ItemResource = load("res://data/models/world/items/materials/femur_shard.tres")
	svc.add_item(splinter, 2)
	svc.add_item(dust, 1)
	svc.add_item(shard, 1)
	var recipes := RecipeService.new()
	recipes.load_recipes()
	var bone: Dictionary = {}
	var high: Dictionary = {}
	for entry: Variant in recipes.all_recipes():
		if not (entry is Dictionary):
			continue
		var rec: Dictionary = entry
		if str(rec.get("id", "")) == "craft_bone_watch_weapon":
			bone = rec
		if int(rec.get("craft_level", 0)) >= 18 and high.is_empty():
			high = rec
	assert(not bone.is_empty(), "bone watch recipe loaded")
	assert(not high.is_empty(), "high-level recipe loaded")
	assert(recipes.can_craft(svc, bone, 10), "dock cap allows bone watch")
	assert(recipes.craft(svc, bone, 10), "craft bone watch weapon")
	var blade: ItemResource = load("res://data/models/world/items/equipment/bone_watch/weapon.tres")
	assert(svc.get_quantity(blade) == 1, "crafted result in bag")
	assert(svc.get_quantity(splinter) == 0, "mats consumed")
	assert(svc.get_quantity(dust) == 0, "grave dust consumed")
	assert(svc.get_quantity(shard) == 0, "femur shard consumed")
	assert(svc.get_fils() == 100 - int(bone.get("fils_cost", 0)), "fils paid")
	assert(not recipes.can_craft(svc, high, 10), "dock cap blocks high recipe")
	print("OK  craft consumes mats; NPC cap blocks high recipes")


func _test_equip_min_level() -> void:
	var svc := _mem_inv()
	var progress := FakeProgress.new()
	progress.lvl = 1
	svc.progress_service = progress
	var crown: ItemResource = load("res://data/models/world/items/equipment/unfinished_crown/weapon.tres")
	svc.add_item(crown, 1)
	assert(not svc.can_equip("knight", crown), "lv 1 cannot wear min_level 8")
	assert(not svc.equip("knight", crown), "equip rejects underleveled")
	assert(svc.get_equipped("knight", ItemResource.EquipSlot.WEAPON) == null, "slot empty")
	progress.lvl = 8
	assert(svc.can_equip("knight", crown), "lv 8 can wear it")
	assert(svc.equip("knight", crown), "equip succeeds at min_level")
	assert(svc.get_equipped("knight", ItemResource.EquipSlot.WEAPON) == crown, "crown equipped")
	print("OK  equip() rejects underleveled gear")


func _test_set_bonus() -> void:
	var pieces: Array[ItemResource] = [
		load("res://data/models/world/items/equipment/bone_watch/weapon.tres"),
		load("res://data/models/world/items/equipment/bone_watch/helmet.tres"),
		load("res://data/models/world/items/equipment/bone_watch/chestplate.tres"),
		load("res://data/models/world/items/equipment/bone_watch/bracelet_left.tres"),
		load("res://data/models/world/items/equipment/bone_watch/bracelet_right.tres"),
		load("res://data/models/world/items/equipment/bone_watch/pants.tres"),
		load("res://data/models/world/items/equipment/bone_watch/boots.tres"),
	]
	var kit: StatsResource = load("res://data/models/world/stats/hero/knight.tres")
	var svc6 := _mem_inv()
	svc6.inventory.equipment["knight"] = {}
	for i: int in range(6):
		svc6.inventory.equipment["knight"][pieces[i].equip_slot] = pieces[i]
	var stats6 := Stats.new()
	stats6.import_stats(kit)
	var base_vit: int = stats6.vitality
	svc6.apply_equipment_to_stats("knight", stats6)
	var piece_vit: int = 0
	for i: int in range(6):
		piece_vit += int(pieces[i].stat_modifiers.get("vitality", 0))
	assert(stats6.vitality == base_vit + piece_vit, "6 pieces apply piece mods only")
	assert(int(svc6.get_equipped_set_progress("knight")["count"]) == 6, "set progress 6/7")

	var svc7 := _mem_inv()
	svc7.inventory.equipment["knight"] = {}
	for piece: ItemResource in pieces:
		svc7.inventory.equipment["knight"][piece.equip_slot] = piece
	var stats7 := Stats.new()
	stats7.import_stats(kit)
	svc7.apply_equipment_to_stats("knight", stats7)
	var all_piece_vit: int = piece_vit + int(pieces[6].stat_modifiers.get("vitality", 0))
	var bonus: Dictionary = svc7.get_set_bonus("bone_watch")
	assert(stats7.vitality == base_vit + all_piece_vit + int(bonus.get("vitality", 0)), "7 pieces apply set bonus")
	assert(int(svc7.get_equipped_set_progress("knight")["count"]) == 7, "set progress 7/7")
	print("OK  7 matching set_id pieces apply bonus; 6 do not")
