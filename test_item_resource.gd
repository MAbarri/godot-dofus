extends SceneTree
## Regression test: ItemResource .tres files load and parse correctly.
## Run: timeout 30 <godot> --headless --path . --script test_item_resource.gd

func _initialize() -> void:
	var cases := [
		["res://data/models/world/items/iron_sword.tres",   ItemResource.ItemType.EQUIPMENT,  "Iron Sword",    ItemResource.EquipSlot.WEAPON],
		["res://data/models/world/items/leather_armor.tres", ItemResource.ItemType.EQUIPMENT, "Leather Armor", ItemResource.EquipSlot.CHESTPLATE],
		["res://data/models/world/items/health_potion.tres", ItemResource.ItemType.CONSUMABLE,"Health Potion", ItemResource.EquipSlot.HELMET],
		["res://data/models/world/items/npc_item.tres",      ItemResource.ItemType.CONSUMABLE,"NPC Item",      ItemResource.EquipSlot.HELMET],
		["res://data/models/world/items/reversi_sigil.tres", ItemResource.ItemType.EQUIPMENT, "Reversi Sigil", ItemResource.EquipSlot.BRACELET_LEFT],
	]
	var ok := true
	for c in cases:
		var item: ItemResource = load(c[0]) as ItemResource
		if not item: printerr("FAIL load: ", c[0]); ok = false; continue
		if item.item_type != c[1]: printerr("FAIL item_type: ", c[0]); ok = false; continue
		if item.item_name != c[2]: printerr("FAIL item_name: ", c[0]); ok = false; continue
		print("OK  ", item.item_name, "  type=", ItemResource.ItemType.keys()[item.item_type])
	# Check sword's stat modifier and granted spell
	var sword: ItemResource = load("res://data/models/world/items/iron_sword.tres")
	assert(sword.stat_modifiers.get("strength") == 8, "sword strength modifier")
	assert(sword.granted_spell != null, "sword has granted_spell")
	print("OK  Iron Sword  stat_modifier strength=", sword.stat_modifiers["strength"], "  granted=", sword.granted_spell.spell_name)
	var npc_item: ItemResource = load("res://data/models/world/items/npc_item.tres")
	assert(npc_item.effect_type == ItemResource.EffectType.RESTORE, "npc item restore effect")
	assert(npc_item.mp_amount == 10, "npc item +10 MP")
	assert(npc_item.ap_amount == 10, "npc item +10 AP")
	print("OK  NPC Item  restore +", npc_item.mp_amount, " MP +", npc_item.ap_amount, " AP")
	var sigil: ItemResource = load("res://data/models/world/items/reversi_sigil.tres")
	assert(sigil.granted_spell != null, "sigil has granted_spell")
	assert(sigil.granted_spell.spell_name == "Domi Reversi", "sigil grants Domi Reversi")
	assert(sigil.granted_spell.has_kind(SpellEffect.Kind.CONVERT), "Domi Reversi converts")
	print("OK  Reversi Sigil  granted=", sigil.granted_spell.spell_name)
	if ok:
		print("\nAll ItemResource tests PASSED")
		quit(0)
	else:
		printerr("\nSome tests FAILED")
		quit(1)
