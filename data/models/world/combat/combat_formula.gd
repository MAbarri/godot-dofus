class_name CombatFormula
extends RefCounted

const RESIST_CAP: float = 80.0
const HP_PER_LEVEL: int = 10
const KIT_HP_MULT: int = 3
const STATS_PER_RESIST_PERCENT: int = 4
const SPELL_DAMAGE_MULT: float = 2.0

static var _rng: RandomNumberGenerator


static func xp_multiplier(wisdom: int) -> float:
	return 1.0 + float(maxi(0, wisdom)) / 100.0


static func drop_multiplier(wisdom: int) -> float:
	return 1.0 + float(maxi(0, wisdom)) / 100.0


static func extra_levels(level: int) -> int:
	return maxi(0, level - 1)


static func max_health_from(base_max_health: int, vitality: int, level: int = 1) -> int:
	var kit: int = maxi(1, base_max_health) * KIT_HP_MULT
	var base: int = kit + HP_PER_LEVEL * extra_levels(level)
	return maxi(1, roundi(float(base) * (1.0 + float(maxi(0, vitality)) / 100.0)))


static func damage_stat_bonus(stats: Stats, damage_type: SpellResource.DamageType) -> int:
	match damage_type:
		SpellResource.DamageType.PHYSICAL:
			return stats.strength + stats.agility
		SpellResource.DamageType.EARTH:
			return stats.strength
		SpellResource.DamageType.AIR:
			return stats.agility
		SpellResource.DamageType.FIRE, SpellResource.DamageType.WATER:
			return stats.intelligence
		_:
			return 0


static func resist_percent(stats: Stats, damage_type: SpellResource.DamageType) -> float:
	var base: float = 0.0
	match damage_type:
		SpellResource.DamageType.PHYSICAL:
			base = stats.resist_physical
		SpellResource.DamageType.EARTH:
			base = stats.resist_earth
		SpellResource.DamageType.WATER:
			base = stats.resist_water
		SpellResource.DamageType.FIRE:
			base = stats.resist_fire
		SpellResource.DamageType.AIR:
			base = stats.resist_air
	var from_stats: float = float(maxi(0, damage_stat_bonus(stats, damage_type)) / STATS_PER_RESIST_PERCENT)
	return clampf(base + from_stats, 0.0, RESIST_CAP)


static func resolve_damage(
		attacker: Stats,
		defender: Stats,
		base_damage: int,
		damage_type: SpellResource.DamageType,
		rng: RandomNumberGenerator = null,
		allow_crit: bool = true
	) -> Dictionary:
	if base_damage <= 0:
		return { "amount": 0, "crit": false }
	var scaled: float = float(base_damage) * SPELL_DAMAGE_MULT
	var outgoing: float = scaled * (1.0 + float(damage_stat_bonus(attacker, damage_type)) / 100.0)
	outgoing *= maxf(0.1, 1.0 + float(attacker.power) / 100.0)
	var crit: bool = false
	var gen: RandomNumberGenerator = rng
	if gen == null:
		if _rng == null:
			_rng = RandomNumberGenerator.new()
			_rng.randomize()
		gen = _rng
	if allow_crit and gen.randf() * 100.0 < attacker.crit_rate:
		crit = true
		outgoing *= 1.0 + attacker.crit_damage / 100.0
	var incoming: float = outgoing * (1.0 - resist_percent(defender, damage_type) / 100.0)
	return { "amount": maxi(0, roundi(incoming)), "crit": crit }
