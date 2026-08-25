class_name ItemResource
extends Resource
## Data definition for a single item that can be equipped or consumed.
##
## Items come in two flavours:
## - [enum ItemType.EQUIPMENT]: passive gear worn in a slot.  Provides stat
##   modifiers and optionally grants a bonus [SpellResource] (e.g. a sword's
##   special skill).  One item per [enum EquipSlot] per hero.
## - [enum ItemType.CONSUMABLE]: one-shot or stackable items used in combat.
##   Costs AP and resolves like a spell (same effect fields, duck-typed by
##   [TacticsPawnCombatService]).
##
## Authored as .tres files in [code]data/models/world/items/[/code] and
## referenced by [PartyInventoryResource] at runtime.  The [InventoryService]
## handles equip/unequip, stat modifier aggregation, and consumable use.

## Whether this item is passive equipment or an active consumable.
enum ItemType {
	EQUIPMENT,   ## Worn in a slot; grants stat modifiers and/or a bonus spell
	CONSUMABLE,  ## Used in combat; costs AP; applies a one-shot effect
}

## The gear slot this item occupies (only relevant for EQUIPMENT items).
## NOTE: Indices are persisted as dictionary keys in [code]player_inventory.json[/code]
## (see [InventoryService]) — do not reorder existing entries, only append.
enum EquipSlot {
	WEAPON,          ## Main hand / weapon slot
	HELMET,          ## Head slot
	CHESTPLATE,      ## Torso / body armour slot
	BRACELET_LEFT,   ## Left wrist slot
	BRACELET_RIGHT,  ## Right wrist slot
	PANTS,           ## Leg slot
	BOOTS,           ## Foot slot
}

## What a consumable does when used (mirrors [SpellResource.EffectType]).
## Only relevant when [member item_type] == [enum ItemType.CONSUMABLE].
enum EffectType {
	DAMAGE,   ## Deals damage to the target
	HEAL,     ## Restores HP to the target
	SHIELD,   ## Adds a damage-absorbing shield to the target
	RESTORE,  ## Restores MP and/or AP to the target (see mp_amount / ap_amount)
}

#region Common fields
## Display name shown in the inventory UI
@export var item_name: String = "Unnamed Item"
## Icon shown in the inventory and hotbar  (res:// path to a .png)
@export_file("*.png") var icon: String = ""
## Short description displayed in the item tooltip
@export_multiline var description: String = ""
## Whether this is equipment or a consumable
@export var item_type: ItemType = ItemType.CONSUMABLE
#endregion

#region Equipment-only fields  (used when item_type == EQUIPMENT)
## Which slot this equipment occupies on the hero
@export var equip_slot: EquipSlot = EquipSlot.HELMET
## Flat stat bonuses applied while this item is equipped.
## Keys must match field names on [StatsResource] (e.g. "strength", "max_health").
## Example: { "strength": 5, "max_health": 20 }
@export var stat_modifiers: Dictionary = {}
## Optional spell granted to the hero while this item is equipped.
## Appended to [member StatsResource.spells] at pawn-spawn time so it appears
## in the hotbar alongside class spells.  Leave null for no granted spell.
@export var granted_spell: SpellResource = null
#endregion

#region Consumable-only fields  (used when item_type == CONSUMABLE)
## Who this consumable is allowed to target (mirrors [SpellResource.TargetType])
@export var target_type: SpellResource.TargetType = SpellResource.TargetType.SELF_ONLY
## What this consumable does on use
@export var effect_type: EffectType = EffectType.HEAL
## AP cost to use this item in combat
@export_range(0, 99) var ap_cost: int = 3
## Maximum tile distance (BFS hops) to a valid target.
## Typically 0 (self-use) or 1 (adjacent ally).
@export_range(0, 20) var max_range: int = 0
## Minimum tile distance (BFS hops) to a valid target.
@export_range(0, 20) var min_range: int = 0

## Base damage dealt (used when effect_type == DAMAGE)
@export_range(0, 999) var damage: int = 0
@export var damage_type: SpellResource.DamageType = SpellResource.DamageType.PHYSICAL
## HP restored on target (used when effect_type == HEAL)
@export_range(0, 999) var heal_amount: int = 0
## Shield points added to target (used when effect_type == SHIELD)
@export_range(0, 999) var shield_amount: int = 0
## MP restored on target (used when effect_type == RESTORE)
@export_range(0, 99) var mp_amount: int = 0
## AP restored on target (used when effect_type == RESTORE)
@export_range(0, 99) var ap_amount: int = 0

## Maximum number of this item that stack in a single inventory slot
@export_range(1, 99) var max_stack: int = 5
#endregion
