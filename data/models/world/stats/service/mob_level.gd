class_name MobLevel
extends RefCounted

const DEFAULT_MIN: int = 1
const DEFAULT_MAX: int = 1

static var _rng: RandomNumberGenerator


static func clamp_level(level: int) -> int:
	return clampi(level, DEFAULT_MIN, ProgressService.MAX_LEVEL)


static func normalize_range(level_min: int, level_max: int) -> Vector2i:
	var lo: int = clamp_level(level_min)
	var hi: int = clamp_level(level_max)
	if lo > hi:
		var swap: int = lo
		lo = hi
		hi = swap
	return Vector2i(lo, hi)


static func roll_level(level_min: int, level_max: int) -> int:
	var rng_range: Vector2i = normalize_range(level_min, level_max)
	if rng_range.x == rng_range.y:
		return rng_range.x
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng.randi_range(rng_range.x, rng_range.y)


static func scaled_copy(base: StatsResource, level: int) -> StatsResource:
	if base == null:
		return null
	var stats: StatsResource = base.duplicate(false) as StatsResource
	apply_to_resource(stats, level)
	return stats


static func apply_to_resource(stats: StatsResource, level: int) -> void:
	if stats == null:
		return
	var placed: int = clamp_level(level)
	var delta: int = maxi(0, placed - 1)
	stats.level = placed
	_apply_strategy_points(stats, delta)
	stats.spells = ProgressService.unlocked_class_spells(stats.spells, placed)
	if stats.xp_reward > 0:
		stats.xp_reward = stats.xp_reward * placed


static func _apply_strategy_points(stats: StatsResource, delta: int) -> void:
	if delta <= 0:
		return
	match stats.strategy:
		0:
			stats.vitality += 2 * delta
			stats.strength += 2 * delta
			stats.wisdom += 1 * delta
		1:
			stats.agility += 2 * delta
			stats.strength += 2 * delta
			stats.vitality += 1 * delta
		2:
			stats.strength += 3 * delta
			stats.vitality += 1 * delta
			stats.agility += 1 * delta
		3:
			stats.agility += 3 * delta
			stats.strength += 1 * delta
			stats.vitality += 1 * delta
		4:
			stats.intelligence += 2 * delta
			stats.wisdom += 2 * delta
			stats.vitality += 1 * delta
		_:
			stats.strength += 2 * delta
			stats.vitality += 2 * delta
			stats.agility += 1 * delta
