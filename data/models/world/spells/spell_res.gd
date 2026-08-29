class_name SpellResource
extends Resource
## Data definition for a single spell/ability that a pawn can cast.
##
## Spells are the only way a pawn performs offensive, healing, or shielding
## actions in combat.  Each class carries a list of [SpellResource]s
## (assigned via [member StatsResource.spells]).  At runtime, the dynamic
## spell hotbar builds one button per spell and routes the cast through the
## generic spell-cast stage machine.

## Who the spell is allowed to target.
enum TargetType {
	ENEMIES_ONLY,    ## Only tiles occupied by enemy pawns
	SELF_ONLY,       ## Only the caster's own tile (range checks bypassed)
	SELF_AND_TEAM,   ## Caster and allied pawns
	EVERYONE,        ## Any occupied tile regardless of faction
}

## What the spell does when it lands.
enum EffectType {
	DAMAGE,  ## Deals damage (optionally steals HP)
	HEAL,    ## Restores health to the target
	SHIELD,  ## Adds a damage-absorbing shield to the target
}

enum DamageType {
	PHYSICAL,
	EARTH,
	WATER,
	FIRE,
	AIR,
}

## Display name shown on the hotbar button
@export var spell_name: String = "Unnamed Spell"
## Icon shown on the hotbar button  (res:// path to a .png)
@export_file("*.png") var icon: String = ""
## Action-Point cost to cast this spell
@export_range(1, 99) var ap_cost: int = 7
## Minimum tile distance (BFS hops) to a valid target.
## 0 means the caster's own tile is a valid target.
@export_range(0, 20) var min_range: int = 1
## Maximum tile distance (BFS hops) to a valid target
@export_range(1, 20) var max_range: int = 1
## Whether this spell requires an unobstructed line of sight.
## Currently stubbed (always passes) -- reserved for a future LOS system.
@export var requires_line_of_sight: bool = false
## Who this spell can be cast on
@export var target_type: TargetType = TargetType.ENEMIES_ONLY
## What this spell does on impact
@export var effect_type: EffectType = EffectType.DAMAGE
## Element used by damage calculation (ignored for heal/shield)
@export var damage_type: DamageType = DamageType.PHYSICAL

# --- Damage effect fields (used when effect_type == DAMAGE) ---
## Base damage dealt to the target
@export_range(0, 999) var damage: int = 0
## How much HP the caster recovers equal to (or capped at) this amount per hit.
## 0 = no lifesteal.  Independent of [member damage] so it can be tuned separately.
@export_range(0, 999) var life_steal_amount: int = 0

# --- Heal effect fields (used when effect_type == HEAL) ---
## How much HP the spell restores on the target
@export_range(0, 999) var heal_amount: int = 0

# --- Shield effect fields (used when effect_type == SHIELD) ---
## How many shield points are added to the target.
## Shield absorbs incoming damage before health is reduced.
## Stacks additively; does not decay over time.
@export_range(0, 999) var shield_amount: int = 0

## Maximum number of times this spell can be cast in a single turn.
## Defaults to 1.  The cast counter is reset at the start of each turn
## alongside AP and MP.
@export_range(1, 10) var max_casts_per_turn: int = 1
@export_range(0, 20) var cooldown_turns: int = 0

@export var uses_caster_range: bool = false
@export var shape: SpellShape.Type = SpellShape.Type.SINGLE
@export_range(0, 20) var shape_size: int = 0
@export_range(0, 20) var shape_size2: int = 0
@export var custom_cells: Array[Vector2i] = []
@export var effects: Array[SpellEffect] = []


func get_effective_max_range(caster_range: int) -> int:
	if not uses_caster_range:
		return max_range
	return maxi(min_range, max_range + caster_range)


func allows_empty_origin() -> bool:
	return shape != SpellShape.Type.SINGLE


func has_kind(kind: SpellEffect.Kind) -> bool:
	for effect: SpellEffect in get_effects():
		if effect.kind == kind:
			return true
	return false


func get_effects() -> Array[SpellEffect]:
	if not effects.is_empty():
		return effects
	var fallback: SpellEffect = SpellEffect.new()
	match effect_type:
		EffectType.HEAL:
			fallback.kind = SpellEffect.Kind.HEAL
			fallback.amount = heal_amount
		EffectType.SHIELD:
			fallback.kind = SpellEffect.Kind.SHIELD
			fallback.amount = shield_amount
		_:
			fallback.kind = SpellEffect.Kind.DAMAGE
			fallback.amount = damage
			fallback.damage_type = damage_type
			fallback.life_steal = life_steal_amount
	return [fallback]


func primary_power() -> int:
	for effect: SpellEffect in get_effects():
		if effect.amount != 0:
			return effect.amount
	return 0


func describe_effects() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for effect: SpellEffect in get_effects():
		parts.append(_describe_effect(effect))
	return " + ".join(parts) if not parts.is_empty() else "—"


func _describe_effect(effect: SpellEffect) -> String:
	var label: String = _kind_label(effect.kind)
	if effect.amount != 0:
		label += " %d" % effect.amount
	if effect.duration > 1:
		label += " %dt" % effect.duration
	if effect.life_steal > 0:
		label += " steal %d" % effect.life_steal
	return label


func _kind_label(kind: SpellEffect.Kind) -> String:
	match kind:
		SpellEffect.Kind.HEAL:
			return "Heal"
		SpellEffect.Kind.SHIELD:
			return "Shield"
		SpellEffect.Kind.PUSH:
			return "Push"
		SpellEffect.Kind.PULL:
			return "Pull"
		SpellEffect.Kind.SWAP:
			return "Swap"
		SpellEffect.Kind.AP:
			return "AP"
		SpellEffect.Kind.MP:
			return "MP"
		SpellEffect.Kind.RANGE_BUFF:
			return "Range+"
		SpellEffect.Kind.RANGE_DEBUFF:
			return "Range-"
		SpellEffect.Kind.POWER_BUFF:
			return "Power+"
		SpellEffect.Kind.POWER_DEBUFF:
			return "Power-"
		SpellEffect.Kind.CRIT_RATE_BUFF:
			return "CritRate+"
		SpellEffect.Kind.CRIT_RATE_DEBUFF:
			return "CritRate-"
		SpellEffect.Kind.CRIT_DAMAGE_BUFF:
			return "CritDmg+"
		SpellEffect.Kind.CRIT_DAMAGE_DEBUFF:
			return "CritDmg-"
		SpellEffect.Kind.POISON:
			return "Poison"
		SpellEffect.Kind.STUN:
			return "Stun"
		SpellEffect.Kind.REFLECT:
			return "Reflect"
		SpellEffect.Kind.CONVERT:
			return "Convert"
		_:
			return "Damage"
