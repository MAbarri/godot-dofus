class_name ItemResource
extends Resource

enum ItemType {
	EQUIPMENT,
	CONSUMABLE,
	CRAFTING,
	QUEST,
}

enum EquipSlot {
	WEAPON,
	HELMET,
	CHESTPLATE,
	BRACELET_LEFT,
	BRACELET_RIGHT,
	PANTS,
	BOOTS,
}

enum EffectType {
	DAMAGE,
	HEAL,
	SHIELD,
	RESTORE,
}

@export var item_name: String = "Unnamed Item"
@export_file("*.png") var icon: String = ""
@export_multiline var description: String = ""
@export var item_type: ItemType = ItemType.CONSUMABLE
@export_range(0, 99) var min_level: int = 1
@export var set_id: String = ""
@export_range(0, 99999) var buy_price: int = 0
@export_range(0, 99999) var sell_price: int = 0
@export var region: String = ""

@export var equip_slot: EquipSlot = EquipSlot.HELMET
@export var stat_modifiers: Dictionary = {}
@export var granted_spell: SpellResource = null

@export var target_type: SpellResource.TargetType = SpellResource.TargetType.SELF_ONLY
@export var effect_type: EffectType = EffectType.HEAL
@export_range(0, 99) var ap_cost: int = 3
@export_range(0, 20) var max_range: int = 0
@export_range(0, 20) var min_range: int = 0
@export_range(0, 999) var damage: int = 0
@export var damage_type: SpellResource.DamageType = SpellResource.DamageType.PHYSICAL
@export_range(0, 999) var heal_amount: int = 0
@export_range(0, 999) var shield_amount: int = 0
@export_range(0, 99) var mp_amount: int = 0
@export_range(0, 99) var ap_amount: int = 0
@export_range(1, 99) var max_stack: int = 5
