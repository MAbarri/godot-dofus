class_name SpellEffect
extends Resource

enum Kind {
	DAMAGE,
	HEAL,
	SHIELD,
	PUSH,
	PULL,
	SWAP,
	AP,
	MP,
	RANGE_BUFF,
	RANGE_DEBUFF,
	POISON,
	STUN,
	REFLECT,
	POWER_BUFF,
	POWER_DEBUFF,
	CRIT_RATE_BUFF,
	CRIT_RATE_DEBUFF,
	CRIT_DAMAGE_BUFF,
	CRIT_DAMAGE_DEBUFF,
	CONVERT,
}

@export var kind: Kind = Kind.DAMAGE
@export var amount: int = 0
@export var damage_type: SpellResource.DamageType = SpellResource.DamageType.PHYSICAL
@export var life_steal: int = 0
@export var duration: int = 1
@export var steal: bool = false
@export var collision_damage: int = 1
