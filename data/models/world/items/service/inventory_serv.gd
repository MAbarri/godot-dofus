class_name InventoryService
extends RefCounted
## Manages the party's shared inventory and per-hero equipment.
##
## Responsibilities:
## 1. Load/save [PartyInventoryResource] ↔ [code]player_inventory.json[/code]
## 2. Equip / unequip items on a hero
## 3. Aggregate stat modifiers and granted spells for a hero at spawn time
## 4. Use consumables in combat (AP spend + effect apply + quantity decrement + save)
##
## Typical lifecycle (mirrors [code]_default_test_player_roster()[/code] in [code]main.gd[/code]):
## 1. [code]InventoryService.load_or_default()[/code] at game start → returns a populated
##    [PartyInventoryResource] stored on [code]main.gd[/code] (or its equivalent).
## 2. At pawn spawn, [code]Stats.import_stats()[/code] calls
##    [code]InventoryService.apply_equipment_to_stats()[/code] to layer in bonuses.
## 3. During combat the HUD calls [code]use_consumable()[/code] when the player picks an item.

const INVENTORY_PATH: String = "res://data/models/world/items/player_inventory.json"

## Maximum number of distinct item stacks the shared party bag can hold at once.
## Enforced by [method add_item]. Equipping an item removes it from the bag (freeing
## a slot); unequipping returns it to the bag (consuming a slot, unless it stacks
## into an existing entry).
const MAX_BAG_STACKS: int = 80
const SETS_PATH: String = "res://data/models/world/items/sets.json"
const SET_DIR: String = "res://data/models/world/items/equipment/"
const SET_PIECES_REQUIRED: int = 7
const NEW_GAME_FILS: int = 80
const ALL_EQUIP_SLOTS: Array[int] = [
	ItemResource.EquipSlot.WEAPON,
	ItemResource.EquipSlot.HELMET,
	ItemResource.EquipSlot.CHESTPLATE,
	ItemResource.EquipSlot.BRACELET_LEFT,
	ItemResource.EquipSlot.BRACELET_RIGHT,
	ItemResource.EquipSlot.PANTS,
	ItemResource.EquipSlot.BOOTS,
]
const SLOT_FILE_NAMES: Dictionary = {
	ItemResource.EquipSlot.WEAPON: "weapon",
	ItemResource.EquipSlot.HELMET: "helmet",
	ItemResource.EquipSlot.CHESTPLATE: "chestplate",
	ItemResource.EquipSlot.BRACELET_LEFT: "bracelet_left",
	ItemResource.EquipSlot.BRACELET_RIGHT: "bracelet_right",
	ItemResource.EquipSlot.PANTS: "pants",
	ItemResource.EquipSlot.BOOTS: "boots",
}

## The single shared inventory for the current play session.
## Set by [method load_or_default] and held here so all subsystems can reference it.
var inventory: PartyInventoryResource = PartyInventoryResource.new()
var progress_service: ProgressService = null
var _set_catalog: Dictionary = {}


## Loads [code]player_inventory.json[/code] into [member inventory] and returns it.
## Creates a blank inventory (and writes the default JSON) if the file is missing.
func load_or_default() -> PartyInventoryResource:
	inventory = PartyInventoryResource.new()

	if not FileAccess.file_exists(INVENTORY_PATH):
		save()   # write an empty skeleton so the file exists
		return inventory

	var file: FileAccess = FileAccess.open(INVENTORY_PATH, FileAccess.READ)
	if not file:
		push_error("InventoryService: could not open %s" % INVENTORY_PATH)
		return inventory

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()

	if not parsed is Dictionary:
		push_warning("InventoryService: inventory JSON is malformed — starting empty")
		return inventory

	apply_dict(parsed)
	return inventory


func to_dict() -> Dictionary:
	var data: Dictionary = {
		"party_bag": {},
		"equipment": {},
		"fils": inventory.fils,
	}
	for res_path: String in inventory.party_bag.keys():
		data["party_bag"][res_path] = inventory.party_bag[res_path]
	for hero_id: String in inventory.equipment.keys():
		var hero_equip: Dictionary = inventory.equipment[hero_id]
		var slots_out: Dictionary = {}
		for slot: int in hero_equip.keys():
			var item: ItemResource = hero_equip[slot] as ItemResource
			if item:
				slots_out[str(slot)] = item.resource_path
		if not slots_out.is_empty():
			data["equipment"][hero_id] = slots_out
	return data


func apply_dict(data: Dictionary) -> void:
	inventory = PartyInventoryResource.new()
	inventory.fils = maxi(0, int(data.get("fils", 0)))
	if data.has("party_bag") and data["party_bag"] is Dictionary:
		for res_path: String in data["party_bag"].keys():
			var qty: int = int(data["party_bag"][res_path])
			if qty > 0 and ResourceLoader.exists(res_path):
				inventory.party_bag[res_path] = qty
	if data.has("equipment") and data["equipment"] is Dictionary:
		for hero_id: String in data["equipment"].keys():
			var slots: Variant = data["equipment"][hero_id]
			if not slots is Dictionary:
				continue
			var hero_equip: Dictionary = {}
			for slot_str: String in slots.keys():
				var slot: int = int(slot_str)
				var item_path: String = str(slots[slot_str])
				if ResourceLoader.exists(item_path):
					var item: ItemResource = load(item_path) as ItemResource
					if item:
						hero_equip[slot] = item
			if not hero_equip.is_empty():
				inventory.equipment[hero_id] = hero_equip


func apply_new_game() -> void:
	inventory = PartyInventoryResource.new()
	var potion: ItemResource = load("res://data/models/world/items/health_potion.tres") as ItemResource
	if potion:
		inventory.party_bag[potion.resource_path] = 5
	var sword: ItemResource = load("res://data/models/world/items/iron_sword.tres") as ItemResource
	var armor: ItemResource = load("res://data/models/world/items/leather_armor.tres") as ItemResource
	var knight_equip: Dictionary = {}
	if sword:
		knight_equip[sword.equip_slot] = sword
	if armor:
		knight_equip[armor.equip_slot] = armor
	if not knight_equip.is_empty():
		inventory.equipment["knight"] = knight_equip
	inventory.fils = NEW_GAME_FILS
	save()


func apply_debug_midgame() -> void:
	apply_new_game()
	var mat_ids: Array[String] = [
		"scrap_iron", "dock_twine", "bone_splinter", "grave_dust", "femur_shard", "rattle_bead",
		"stolen_clasp", "cutpurse_thread", "tax_ledger_scrap", "shadow_oil",
		"horn_chip", "coarse_hide", "goose_down", "war_tusk",
		"river_pebble", "granite_grit", "moss_stone", "quarry_dust",
		"fish_scale", "salt_pearl", "kelp_fiber", "fishbone_needle",
		"heartwood_chip", "amber_sap", "bark_plate", "leaf_gold",
		"bent_nail", "slag_chunk", "union_token", "brick_crumb",
	]
	for mid: String in mat_ids:
		var mat: ItemResource = load("res://data/models/world/items/materials/%s.tres" % mid) as ItemResource
		if mat:
			inventory.party_bag[mat.resource_path] = mini(18, mat.max_stack)
	var cons_ids: Array[String] = [
		"greater_health_potion", "shield_tonic", "stamina_draught", "rally_elixir",
		"earth_flask", "water_flask", "fire_flask", "air_flask",
	]
	for cid: String in cons_ids:
		var cons: ItemResource = load("res://data/models/world/items/consumables/%s.tres" % cid) as ItemResource
		if cons:
			inventory.party_bag[cons.resource_path] = mini(5, cons.max_stack)
	var gear_paths: Array[String] = [
		"res://data/models/world/items/equipment/bone_watch/weapon.tres",
		"res://data/models/world/items/equipment/bone_watch/helmet.tres",
		"res://data/models/world/items/equipment/bone_watch/chestplate.tres",
		"res://data/models/world/items/equipment/bone_watch/bracelet_left.tres",
		"res://data/models/world/items/equipment/bone_watch/bracelet_right.tres",
		"res://data/models/world/items/equipment/bone_watch/pants.tres",
		"res://data/models/world/items/equipment/bone_watch/boots.tres",
		"res://data/models/world/items/equipment/cutpurse/weapon.tres",
		"res://data/models/world/items/equipment/cutpurse/helmet.tres",
		"res://data/models/world/items/equipment/cutpurse/boots.tres",
		"res://data/models/world/items/equipment/farmyard/weapon.tres",
		"res://data/models/world/items/equipment/farmyard/chestplate.tres",
		"res://data/models/world/items/equipment/farmyard/pants.tres",
		"res://data/models/world/items/equipment/pebblehide/helmet.tres",
		"res://data/models/world/items/equipment/pebblehide/chestplate.tres",
		"res://data/models/world/items/equipment/pebblehide/boots.tres",
		"res://data/models/world/items/equipment/tidewell/weapon.tres",
		"res://data/models/world/items/equipment/tidewell/bracelet_left.tres",
		"res://data/models/world/items/equipment/stampede/weapon.tres",
		"res://data/models/world/items/equipment/unfinished_crown/helmet.tres",
		"res://data/models/world/items/equipment/imperial_tithe/weapon.tres",
	]
	for gpath: String in gear_paths:
		if ResourceLoader.exists(gpath):
			var gear: ItemResource = load(gpath) as ItemResource
			if gear:
				inventory.party_bag[gear.resource_path] = 1
	inventory.fils = 8000
	save()


## Serialises [member inventory] back to [code]player_inventory.json[/code].
func save() -> void:
	var data: Dictionary = to_dict()
	var path: String = INVENTORY_PATH
	# Convert res:// → absolute path for FileAccess.open in WRITE mode
	if path.begins_with("res://"):
		path = ProjectSettings.globalize_path(path)

	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if not file:
		push_error("InventoryService: could not write inventory to %s" % path)
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()


# ── Equip / unequip ──────────────────────────────────────────────────────────

## Equips [param item] on [param hero_id] in its designated slot.
##
## [param item] must already be present in the shared [member PartyInventoryResource.party_bag]
## (i.e. it is picked from the bag grid) — one unit is consumed from the bag.
## If the target slot already holds an item, that item is unequipped first and
## returned to the bag (a same-slot "swap").
## Saves immediately. Returns [code]true[/code] on success.
func can_equip(hero_id: String, item: ItemResource) -> bool:
	if item == null or item.item_type != ItemResource.ItemType.EQUIPMENT:
		return false
	if item.min_level <= 1:
		return true
	if progress_service == null:
		return true
	return progress_service.get_level(hero_id) >= item.min_level


func equip(hero_id: String, item: ItemResource, save_now: bool = true) -> bool:
	if item.item_type != ItemResource.ItemType.EQUIPMENT:
		push_warning("InventoryService.equip: item '%s' is not equipment" % item.item_name)
		return false
	if not can_equip(hero_id, item):
		push_warning("InventoryService.equip: '%s' requires level %d" % [item.item_name, item.min_level])
		return false
	if get_quantity(item) <= 0:
		push_warning("InventoryService.equip: '%s' is not in the party bag" % item.item_name)
		return false

	if not inventory.equipment.has(hero_id):
		inventory.equipment[hero_id] = {}

	var slot: int = item.equip_slot
	if inventory.equipment[hero_id].has(slot):
		var previous: ItemResource = inventory.equipment[hero_id][slot] as ItemResource
		if previous:
			add_item(previous, 1)

	consume(item, false)
	inventory.equipment[hero_id][slot] = item
	if save_now:
		save()
	return true


## Removes whatever item is in [param slot] for [param hero_id] and returns it to
## the party bag. No-op if nothing is equipped there. Saves immediately.
## Returns [code]true[/code] if an item was unequipped.
func unequip(hero_id: String, slot: ItemResource.EquipSlot) -> bool:
	if inventory.equipment.has(hero_id) and inventory.equipment[hero_id].has(slot):
		var item: ItemResource = inventory.equipment[hero_id][slot] as ItemResource
		inventory.equipment[hero_id].erase(slot)
		if item:
			add_item(item, 1)
		save()
		return true
	return false


## Returns the [ItemResource] equipped by [param hero_id] in [param slot],
## or [code]null[/code] if that slot is empty.
func get_equipped(hero_id: String, slot: ItemResource.EquipSlot) -> ItemResource:
	if inventory.equipment.has(hero_id) and inventory.equipment[hero_id].has(slot):
		return inventory.equipment[hero_id][slot] as ItemResource
	return null


# ── Stats integration ────────────────────────────────────────────────────────

## Applies the stat modifiers and granted spells from all equipped items for
## [param hero_id] on top of [param stats].
## Called by [method Stats.import_stats] after copying base [StatsResource] fields.
##
## [param hero_id] must match the key used in [member PartyInventoryResource.equipment],
## which is the [code]StatsResource.expertise[/code] value (lowercase, e.g. "knight").
func apply_equipment_to_stats(hero_id: String, stats: Stats) -> void:
	if not inventory.equipment.has(hero_id):
		return
	var set_ids: Array[String] = []
	for slot: int in inventory.equipment[hero_id].keys():
		var item: ItemResource = inventory.equipment[hero_id][slot] as ItemResource
		if not item:
			continue
		apply_stat_modifiers(stats, item.stat_modifiers)
		if item.granted_spell and not stats.spells.has(item.granted_spell):
			stats.spells.append(item.granted_spell)
		set_ids.append(item.set_id)
	if set_ids.size() >= SET_PIECES_REQUIRED:
		var sid: String = set_ids[0]
		var complete: bool = sid != ""
		for other: String in set_ids:
			if other != sid:
				complete = false
				break
		if complete:
			var bonus: Dictionary = get_set_bonus(sid)
			if not bonus.is_empty():
				apply_stat_modifiers(stats, bonus)
	stats._recalculate_derived()


static func apply_stat_modifiers(stats: Stats, modifiers: Dictionary) -> void:
	for stat_key: String in modifiers.keys():
		var raw: Variant = modifiers[stat_key]
		match stat_key:
			"max_health":
				stats.base_max_health += int(raw)
			"vitality":
				stats.vitality += int(raw)
			"strength":
				stats.strength += int(raw)
			"agility":
				stats.agility += int(raw)
			"intelligence":
				stats.intelligence += int(raw)
			"wisdom":
				stats.wisdom += int(raw)
			"mp_max":
				stats.mp_max += int(raw)
			"ap_max":
				stats.ap_max += int(raw)
			"movement":
				stats.movement += int(raw)
			"range", "cast_range":
				stats.cast_range += int(raw)
			"power":
				stats.power += int(raw)
			"resist_physical":
				stats.resist_physical += float(raw)
			"resist_earth":
				stats.resist_earth += float(raw)
			"resist_water":
				stats.resist_water += float(raw)
			"resist_fire":
				stats.resist_fire += float(raw)
			"resist_air":
				stats.resist_air += float(raw)
			"crit_rate":
				stats.crit_rate += float(raw)
			"crit_damage":
				stats.crit_damage += float(raw)
			_:
				push_warning("InventoryService: unknown stat_modifier key '%s'" % stat_key)


func get_fils() -> int:
	return inventory.fils


func add_fils(amount: int) -> void:
	if amount <= 0:
		return
	inventory.fils += amount
	save()


func spend_fils(amount: int) -> bool:
	if amount <= 0:
		return true
	if inventory.fils < amount:
		return false
	inventory.fils -= amount
	save()
	return true


func get_set_catalog() -> Dictionary:
	if _set_catalog.is_empty():
		_load_set_catalog()
	return _set_catalog


func get_set_bonus(set_id: String) -> Dictionary:
	var entry: Variant = get_set_catalog().get(set_id, {})
	if entry is Dictionary:
		var bonus: Variant = (entry as Dictionary).get("bonus", {})
		if bonus is Dictionary:
			return bonus
	return {}


func get_set_name(set_id: String) -> String:
	var entry: Variant = get_set_catalog().get(set_id, {})
	if entry is Dictionary:
		return str((entry as Dictionary).get("name", set_id))
	return set_id


func get_equipped_set_progress(hero_id: String) -> Dictionary:
	var counts: Dictionary = {}
	if not inventory.equipment.has(hero_id):
		return {"set_id": "", "name": "", "count": 0, "required": SET_PIECES_REQUIRED}
	for slot: int in inventory.equipment[hero_id].keys():
		var item: ItemResource = inventory.equipment[hero_id][slot] as ItemResource
		if item == null or item.set_id == "":
			continue
		counts[item.set_id] = int(counts.get(item.set_id, 0)) + 1
	var best_id: String = ""
	var best_n: int = 0
	for sid: String in counts.keys():
		if int(counts[sid]) > best_n:
			best_n = int(counts[sid])
			best_id = sid
	return {
		"set_id": best_id,
		"name": get_set_name(best_id) if best_id != "" else "",
		"count": best_n,
		"required": SET_PIECES_REQUIRED,
	}


func load_set_piece(set_id: String, slot: int) -> ItemResource:
	var fname: String = str(SLOT_FILE_NAMES.get(slot, ""))
	if set_id == "" or fname == "":
		return null
	var path: String = SET_DIR + set_id + "/" + fname + ".tres"
	if ResourceLoader.exists(path):
		return load(path) as ItemResource
	return null


func is_set_piece_equipped(hero_id: String, set_id: String, slot: int) -> bool:
	var current: ItemResource = get_equipped(hero_id, slot)
	return current != null and current.set_id == set_id


func find_owned_set_piece(hero_id: String, set_id: String, slot: int) -> ItemResource:
	if set_id == "":
		return null
	var equipped: ItemResource = get_equipped(hero_id, slot)
	if equipped and equipped.set_id == set_id:
		return equipped
	for item: ItemResource in get_bag_items():
		if item.item_type == ItemResource.ItemType.EQUIPMENT \
				and item.set_id == set_id and int(item.equip_slot) == slot:
			return item
	return null


func owned_set_piece_count(hero_id: String, set_id: String) -> int:
	var n: int = 0
	for slot: int in ALL_EQUIP_SLOTS:
		if find_owned_set_piece(hero_id, set_id, slot) != null:
			n += 1
	return n


func can_equip_set(hero_id: String, set_id: String) -> bool:
	if set_id == "":
		return false
	for slot: int in ALL_EQUIP_SLOTS:
		var piece: ItemResource = find_owned_set_piece(hero_id, set_id, slot)
		if piece == null:
			return false
		if is_set_piece_equipped(hero_id, set_id, slot):
			continue
		if not can_equip(hero_id, piece):
			return false
	return true


func equip_set(hero_id: String, set_id: String) -> bool:
	if not can_equip_set(hero_id, set_id):
		return false
	for slot: int in ALL_EQUIP_SLOTS:
		if is_set_piece_equipped(hero_id, set_id, slot):
			continue
		var piece: ItemResource = find_owned_set_piece(hero_id, set_id, slot)
		if piece == null or not equip(hero_id, piece, false):
			save()
			return false
	save()
	return true


func _load_set_catalog() -> void:
	_set_catalog = {}
	if not FileAccess.file_exists(SETS_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETS_PATH))
	if parsed is Dictionary:
		_set_catalog = parsed


# ── Consumable bag helpers ───────────────────────────────────────────────────

## Returns all consumable [ItemResource]s currently in the party bag
## (items with qty > 0) as an ordered array.  Used to populate the combat hotbar.
func get_available_consumables() -> Array[ItemResource]:
	var result: Array[ItemResource] = []
	for res_path: String in inventory.party_bag.keys():
		if inventory.party_bag[res_path] <= 0:
			continue
		if not ResourceLoader.exists(res_path):
			continue
		var item: ItemResource = load(res_path) as ItemResource
		if item and item.item_type == ItemResource.ItemType.CONSUMABLE:
			result.append(item)
	return result


## Returns every [ItemResource] currently in the party bag (equipment AND
## consumables, qty > 0), as an ordered array.  Used to populate the
## inventory-panel bag grid.
func get_bag_items() -> Array[ItemResource]:
	var result: Array[ItemResource] = []
	for res_path: String in inventory.party_bag.keys():
		if inventory.party_bag[res_path] <= 0:
			continue
		if not ResourceLoader.exists(res_path):
			continue
		var item: ItemResource = load(res_path) as ItemResource
		if item:
			result.append(item)
	return result


## Returns the current stack count for [param item], or 0 if none in bag.
func get_quantity(item: ItemResource) -> int:
	return inventory.party_bag.get(item.resource_path, 0)


## Returns [code]true[/code] if the bag has room for a new distinct item stack
## (i.e. is under [constant MAX_BAG_STACKS]), or if [param item] already has an
## existing stack (in which case it can always absorb more, up to [member ItemResource.max_stack]).
func has_room_for(item: ItemResource) -> bool:
	if inventory.party_bag.has(item.resource_path):
		return true
	return inventory.party_bag.size() < MAX_BAG_STACKS


## Adds [param qty] copies of [param item] to the party bag (respects [member ItemResource.max_stack]
## and the shared [constant MAX_BAG_STACKS] cap on distinct stacks).
## Saves immediately. Returns [code]true[/code] if any quantity was added.
func add_item(item: ItemResource, qty: int = 1) -> bool:
	var path: String = item.resource_path
	if not inventory.party_bag.has(path) and inventory.party_bag.size() >= MAX_BAG_STACKS:
		push_warning("InventoryService.add_item: party bag is full (%d/%d stacks) — cannot add '%s'" % [
			inventory.party_bag.size(), MAX_BAG_STACKS, item.item_name])
		return false
	var current: int = inventory.party_bag.get(path, 0)
	inventory.party_bag[path] = mini(current + qty, item.max_stack)
	save()
	return true


## Removes one use of [param item] from the party bag.
## Call this AFTER the item's effect has been successfully applied.
## Saves immediately.  Removes the key entirely when qty reaches 0.
func consume(item: ItemResource, save_now: bool = true) -> void:
	var path: String = item.resource_path
	if not inventory.party_bag.has(path):
		push_warning("InventoryService.consume: '%s' not in party bag" % item.item_name)
		return
	inventory.party_bag[path] -= 1
	if inventory.party_bag[path] <= 0:
		inventory.party_bag.erase(path)
	if save_now:
		save()


# ── In-combat consumable use ─────────────────────────────────────────────────

## Applies [param item]'s effect to [param target_pawn], spends AP from [param caster_pawn],
## and decrements the party bag.
##
## Mirrors [method TacticsPawnCombatService.cast_spell_on_pawn]'s one-shot guard pattern:
## - Caller must set [member TacticsPawnResource.has_applied_spell_effect] = false before
##   the animation window.
## - This method does nothing if the guard is already true (already applied this frame-loop).
## - Sets the guard to true after applying, so re-entrant calls in the same animation window
##   are safely ignored.
##
## Returns [code]true[/code] when the effect was applied, [code]false[/code] if skipped
## (guard already set, or not enough AP).
func use_consumable(caster_pawn: TacticsPawn, target_pawn: TacticsPawn, item: ItemResource) -> bool:
	if item.item_type != ItemResource.ItemType.CONSUMABLE:
		return false
	if caster_pawn.res.has_applied_spell_effect:
		return false   # one-shot guard — already applied this animation frame
	if caster_pawn.res.ap_current < item.ap_cost:
		push_warning("InventoryService.use_consumable: not enough AP (%d < %d)" % [
			caster_pawn.res.ap_current, item.ap_cost])
		return false
	if get_quantity(item) <= 0:
		push_warning("InventoryService.use_consumable: '%s' not in party bag" % item.item_name)
		return false

	if item.ap_cost > 0:
		caster_pawn.res.ap_current -= item.ap_cost
	caster_pawn.res.has_applied_spell_effect = true
	BattleJournal.add_used(caster_pawn.stats.get_display_name(), item.item_name)
	if item.ap_cost > 0:
		BattleJournal.add_ap(item.ap_cost)
	match item.effect_type:
		ItemResource.EffectType.DAMAGE:
			var resolved: Dictionary = CombatFormula.resolve_damage(
				caster_pawn.stats, target_pawn.stats, item.damage, item.damage_type)
			var amount: int = int(resolved.get("amount", 0))
			var crit: bool = bool(resolved.get("crit", false))
			target_pawn.stats.apply_damage(amount, target_pawn.res)
			CombatFloatText.show_damage(target_pawn, amount, crit, item.damage_type)
			BattleJournal.add_damage(target_pawn.stats.get_display_name(), amount, item.damage_type)
			if DebugLog.debug_enabled:
				print("[Item] '%s' dealt %d damage to %s" % [item.item_name, amount, target_pawn.stats.override_name])
		ItemResource.EffectType.HEAL:
			target_pawn.stats.apply_to_curr_health(item.heal_amount)
			CombatFloatText.show_heal(target_pawn, item.heal_amount)
			BattleJournal.add_heal(target_pawn.stats.get_display_name(), item.heal_amount)
			if DebugLog.debug_enabled:
				print("[Item] '%s' restored %d HP to %s" % [item.item_name, item.heal_amount, target_pawn.stats.override_name])
		ItemResource.EffectType.SHIELD:
			target_pawn.res.shield_current += item.shield_amount
			CombatFloatText.show_shield(target_pawn, item.shield_amount)
			BattleJournal.add_shield(target_pawn.stats.get_display_name(), item.shield_amount)
			if DebugLog.debug_enabled:
				print("[Item] '%s' added %d shield to %s" % [item.item_name, item.shield_amount, target_pawn.stats.override_name])
		ItemResource.EffectType.RESTORE:
			target_pawn.res.mp_current = maxi(0, target_pawn.res.mp_current + item.mp_amount)
			target_pawn.res.ap_current = maxi(0, target_pawn.res.ap_current + item.ap_amount)
			if DebugLog.debug_enabled:
				print("[Item] '%s' restored %d MP and %d AP to %s" % [
					item.item_name, item.mp_amount, item.ap_amount, target_pawn.stats.override_name])
	# Decrement party bag
	consume(item)
	return true
