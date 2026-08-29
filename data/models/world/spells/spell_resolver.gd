class_name SpellResolver
extends RefCounted


static func effective_cast_range(stats: Stats, pawn_res: TacticsPawnResource) -> int:
	var value: int = stats.cast_range
	if pawn_res == null:
		return value
	for status: Dictionary in pawn_res.statuses:
		if int(status.get("turns_left", 0)) <= 0:
			continue
		value += int(status.get("range_delta", 0))
	return value


static func effective_power(stats: Stats, pawn_res: TacticsPawnResource) -> int:
	return stats.power + _status_total(pawn_res, "power_delta")


static func effective_crit_rate(stats: Stats, pawn_res: TacticsPawnResource) -> float:
	return stats.crit_rate + float(_status_total(pawn_res, "crit_rate_delta"))


static func effective_crit_damage(stats: Stats, pawn_res: TacticsPawnResource) -> float:
	return stats.crit_damage + float(_status_total(pawn_res, "crit_damage_delta"))


static func action_max_range(action: Resource, caster: TacticsPawn) -> int:
	if action is SpellResource and caster:
		return (action as SpellResource).get_effective_max_range(
			effective_cast_range(caster.stats, caster.res))
	return int(action.max_range)


static func tick_statuses(stats: Stats, pawn_res: TacticsPawnResource) -> Dictionary:
	var result: Dictionary = {"dot": 0, "skipped": false}
	if stats == null or pawn_res == null:
		return result
	var kept: Array[Dictionary] = []
	for status: Dictionary in pawn_res.statuses:
		var kind: String = str(status.get("kind", ""))
		var turns_left: int = int(status.get("turns_left", 0))
		if kind == "poison" and turns_left > 0:
			var attacker: Stats = _snapshot_to_stats(status)
			var dtype: SpellResource.DamageType = status.get("damage_type", SpellResource.DamageType.PHYSICAL) as SpellResource.DamageType
			var resolved: Dictionary = CombatFormula.resolve_damage(
				attacker, stats, int(status.get("amount", 0)), dtype, null, false)
			var amount: int = int(resolved.get("amount", 0))
			if amount > 0:
				stats.apply_damage(amount, pawn_res)
				result["dot"] = int(result["dot"]) + amount
				if stats:
					BattleJournal.add_damage(stats.get_display_name(), amount, dtype, "poison")
			attacker.free()
		if kind == "stun" and turns_left > 0:
			result["skipped"] = true
		turns_left -= 1
		if turns_left > 0:
			status["turns_left"] = turns_left
			kept.append(status)
	pawn_res.statuses = kept
	return result


static func apply_cast(caster: TacticsPawn, origin_tile: TacticsTile, primary: TacticsPawn, spell: SpellResource) -> void:
	if caster == null or spell == null:
		return
	var origin: TacticsTile = origin_tile
	if origin == null and primary:
		origin = primary.get_tile()
	if origin == null:
		origin = caster.get_tile()
	if origin == null:
		return
	var caster_cell: Vector2i = cell_of(caster.get_tile())
	var origin_cell: Vector2i = cell_of(origin)
	var facing: Vector2i = SpellShape.cardinal_from(caster_cell, origin_cell)
	var affected: Array[Vector2i] = SpellShape.cells(
		origin_cell, facing, spell.shape, spell.shape_size, spell.shape_size2, spell.custom_cells)
	var tiles_root: Node = origin.get_parent()
	var tile_by_cell: Dictionary = _index_tiles(tiles_root)
	for effect: SpellEffect in spell.get_effects():
		_apply_effect(caster, primary, spell, facing, affected, tile_by_cell, effect)


static func affected_cells(caster: TacticsPawn, origin: TacticsTile, spell: SpellResource) -> Array[Vector2i]:
	if caster == null or origin == null or spell == null:
		return []
	var caster_cell: Vector2i = cell_of(caster.get_tile())
	var origin_cell: Vector2i = cell_of(origin)
	var facing: Vector2i = SpellShape.cardinal_from(caster_cell, origin_cell)
	return SpellShape.cells(
		origin_cell, facing, spell.shape, spell.shape_size, spell.shape_size2, spell.custom_cells)


static func count_affected(
		caster: TacticsPawn,
		origin: TacticsTile,
		spell: SpellResource,
		candidates: Array
	) -> int:
	if origin == null:
		return 0
	var n: int = 0
	var tile_by_cell: Dictionary = _index_tiles(origin.get_parent())
	for pawn: TacticsPawn in _pawns_in_cells(affected_cells(caster, origin, spell), tile_by_cell):
		if not candidates.has(pawn):
			continue
		if _faction_ok(caster, pawn, spell):
			n += 1
	return n


static func cell_of(tile: TacticsTile) -> Vector2i:
	if tile == null:
		return Vector2i.ZERO
	return Vector2i(roundi(tile.global_position.x), roundi(tile.global_position.z))


static func _apply_effect(
		caster: TacticsPawn,
		primary: TacticsPawn,
		spell: SpellResource,
		facing: Vector2i,
		affected: Array[Vector2i],
		tile_by_cell: Dictionary,
		effect: SpellEffect
	) -> void:
	match effect.kind:
		SpellEffect.Kind.SWAP:
			if primary and primary != caster:
				_swap_pawns(caster, primary)
			return
		SpellEffect.Kind.PUSH, SpellEffect.Kind.PULL:
			var movers: Array[TacticsPawn] = _pawns_in_cells(affected, tile_by_cell)
			if movers.is_empty() and primary:
				movers.append(primary)
			for pawn: TacticsPawn in movers:
				if pawn == caster:
					continue
				if not _faction_ok(caster, pawn, spell):
					continue
				var dir: Vector2i
				if effect.kind == SpellEffect.Kind.PULL:
					dir = SpellShape.cardinal_from(cell_of(pawn.get_tile()), cell_of(caster.get_tile()))
				else:
					dir = facing
					if dir == Vector2i.ZERO:
						dir = SpellShape.cardinal_from(cell_of(caster.get_tile()), cell_of(pawn.get_tile()))
				_forced_move(caster, pawn, dir, effect.amount, effect.collision_damage, tile_by_cell)
				var move_label: String = "Push" if effect.kind == SpellEffect.Kind.PUSH else "Pull"
				CombatFloatText.show_status(pawn, move_label, CombatFloatText.COLOR_UTILITY)
			return
		_:
			pass
	var targets: Array[TacticsPawn] = _pawns_in_cells(affected, tile_by_cell)
	if targets.is_empty() and primary:
		targets.append(primary)
	for pawn: TacticsPawn in targets:
		if not _faction_ok(caster, pawn, spell):
			continue
		_apply_to_pawn(caster, pawn, effect)


static func _apply_to_pawn(caster: TacticsPawn, target: TacticsPawn, effect: SpellEffect) -> void:
	match effect.kind:
		SpellEffect.Kind.DAMAGE:
			_deal_spell_damage(caster, target, effect.amount, effect.damage_type, effect.life_steal, true)
		SpellEffect.Kind.HEAL:
			target.stats.apply_to_curr_health(effect.amount)
			CombatFloatText.show_heal(target, effect.amount)
			BattleJournal.add_heal(target.stats.get_display_name(), effect.amount)
		SpellEffect.Kind.SHIELD:
			target.res.shield_current += effect.amount
			CombatFloatText.show_shield(target, effect.amount)
			BattleJournal.add_shield(target.stats.get_display_name(), effect.amount)
		SpellEffect.Kind.AP:
			_shift_points(caster, target, true, effect.amount, effect.steal)
		SpellEffect.Kind.MP:
			_shift_points(caster, target, false, effect.amount, effect.steal)
		SpellEffect.Kind.RANGE_BUFF:
			_add_status(target, {"kind": "range", "range_delta": effect.amount, "turns_left": maxi(1, effect.duration)})
			_float_signed(target, effect.amount, "Range", true)
		SpellEffect.Kind.RANGE_DEBUFF:
			_add_status(target, {"kind": "range", "range_delta": -effect.amount, "turns_left": maxi(1, effect.duration)})
			_float_signed(target, effect.amount, "Range", false)
		SpellEffect.Kind.POWER_BUFF:
			_add_status(target, {"kind": "power", "power_delta": effect.amount, "turns_left": maxi(1, effect.duration)})
			_float_signed(target, effect.amount, "Power", true)
		SpellEffect.Kind.POWER_DEBUFF:
			_add_status(target, {"kind": "power", "power_delta": -effect.amount, "turns_left": maxi(1, effect.duration)})
			_float_signed(target, effect.amount, "Power", false)
		SpellEffect.Kind.CRIT_RATE_BUFF:
			_add_status(target, {"kind": "crit_rate", "crit_rate_delta": effect.amount, "turns_left": maxi(1, effect.duration)})
			_float_signed(target, effect.amount, "Crit", true)
		SpellEffect.Kind.CRIT_RATE_DEBUFF:
			_add_status(target, {"kind": "crit_rate", "crit_rate_delta": -effect.amount, "turns_left": maxi(1, effect.duration)})
			_float_signed(target, effect.amount, "Crit", false)
		SpellEffect.Kind.CRIT_DAMAGE_BUFF:
			_add_status(target, {"kind": "crit_damage", "crit_damage_delta": effect.amount, "turns_left": maxi(1, effect.duration)})
			_float_signed(target, effect.amount, "CritDmg", true)
		SpellEffect.Kind.CRIT_DAMAGE_DEBUFF:
			_add_status(target, {"kind": "crit_damage", "crit_damage_delta": -effect.amount, "turns_left": maxi(1, effect.duration)})
			_float_signed(target, effect.amount, "CritDmg", false)
		SpellEffect.Kind.POISON:
			var snap: Dictionary = _stats_snapshot(caster.stats)
			snap["power"] = effective_power(caster.stats, caster.res)
			snap["crit_damage"] = effective_crit_damage(caster.stats, caster.res)
			snap["kind"] = "poison"
			snap["amount"] = effect.amount
			snap["damage_type"] = effect.damage_type
			snap["turns_left"] = maxi(1, effect.duration)
			_add_status(target, snap)
			CombatFloatText.show_status(target, "Poison %d" % effect.amount, CombatFloatText.COLOR_POISON)
		SpellEffect.Kind.STUN:
			_add_status(target, {"kind": "stun", "turns_left": maxi(1, effect.duration)})
			CombatFloatText.show_status(target, "Stun", CombatFloatText.COLOR_DEBUFF)
		SpellEffect.Kind.REFLECT:
			_add_status(target, {"kind": "reflect", "amount": effect.amount, "turns_left": maxi(1, effect.duration)})
			CombatFloatText.show_status(target, "Reflect %d%%" % effect.amount, CombatFloatText.COLOR_SHIELD)
		SpellEffect.Kind.CONVERT:
			convert_pawn(caster, target)


static func _deal_spell_damage(
		caster: TacticsPawn,
		target: TacticsPawn,
		base: int,
		damage_type: SpellResource.DamageType,
		life_steal: int,
		allow_crit: bool
	) -> int:
	var attacker: Stats = _stats_with_statuses(caster.stats, caster.res)
	var resolved: Dictionary = CombatFormula.resolve_damage(
		attacker, target.stats, base, damage_type, null, allow_crit)
	attacker.free()
	var amount: int = int(resolved.get("amount", 0))
	var crit: bool = bool(resolved.get("crit", false))
	if amount <= 0:
		return 0
	target.stats.apply_damage(amount, target.res)
	CombatFloatText.show_damage(target, amount, crit, damage_type)
	BattleJournal.add_damage(target.stats.get_display_name(), amount, damage_type)
	if life_steal > 0:
		var stolen: int = mini(life_steal, amount)
		caster.stats.apply_to_curr_health(stolen)
		CombatFloatText.show_heal(caster, stolen)
	_try_reflect(caster, target, amount)
	return amount


static func _try_reflect(caster: TacticsPawn, target: TacticsPawn, incoming: int) -> void:
	if caster == null or target == null or incoming <= 0:
		return
	if caster == target:
		return
	if caster.res.is_reflecting or target.res.is_reflecting:
		return
	var percent: int = 0
	for status: Dictionary in target.res.statuses:
		if str(status.get("kind", "")) == "reflect" and int(status.get("turns_left", 0)) > 0:
			percent = maxi(percent, int(status.get("amount", 0)))
	if percent <= 0:
		return
	var reflected: int = maxi(0, roundi(float(incoming) * float(percent) / 100.0))
	if reflected <= 0:
		return
	target.res.is_reflecting = true
	caster.stats.apply_damage(reflected, caster.res)
	CombatFloatText.show_damage(caster, reflected, false, SpellResource.DamageType.PHYSICAL)
	BattleJournal.add_damage(caster.stats.get_display_name(), reflected, SpellResource.DamageType.PHYSICAL, "reflect")
	target.res.is_reflecting = false


static func _shift_points(caster: TacticsPawn, target: TacticsPawn, is_ap: bool, amount: int, steal: bool) -> void:
	var stat: String = "AP" if is_ap else "MP"
	if steal:
		var taken: int = _add_point(target, is_ap, -absi(amount))
		var gained: int = _add_point(caster, is_ap, absi(taken))
		if taken != 0:
			_float_signed(target, absi(taken), stat, false)
		if gained != 0:
			_float_signed(caster, absi(gained), stat, true)
	else:
		var changed: int = _add_point(target, is_ap, amount)
		if changed != 0:
			_float_signed(target, absi(changed), stat, changed > 0)


static func _add_point(pawn: TacticsPawn, is_ap: bool, delta: int) -> int:
	if is_ap:
		var before: int = pawn.res.ap_current
		pawn.res.ap_current = maxi(0, pawn.res.ap_current + delta)
		return pawn.res.ap_current - before
	var before_mp: int = pawn.res.mp_current
	pawn.res.mp_current = maxi(0, pawn.res.mp_current + delta)
	return pawn.res.mp_current - before_mp


static func _forced_move(
		caster: TacticsPawn,
		target: TacticsPawn,
		dir: Vector2i,
		distance: int,
		per_tile: int,
		tile_by_cell: Dictionary
	) -> void:
	if distance <= 0 or dir == Vector2i.ZERO:
		return
	var start_tile: TacticsTile = target.get_tile()
	var start: Vector2i = cell_of(start_tile)
	var walked: int = 0
	var last_cell: Vector2i = start
	var hit_gap: bool = false
	var hit_body: TacticsPawn = null
	for _i: int in range(distance):
		var next_cell: Vector2i = last_cell + dir
		if not tile_by_cell.has(next_cell):
			hit_gap = true
			break
		var next_tile: TacticsTile = tile_by_cell[next_cell] as TacticsTile
		var occupier: TacticsPawn = next_tile.get_tile_occupier() as TacticsPawn
		if occupier != null and occupier != target:
			hit_body = occupier
			break
		last_cell = next_cell
		walked += 1
	if last_cell != start and tile_by_cell.has(last_cell):
		var dest: TacticsTile = tile_by_cell[last_cell] as TacticsTile
		target.global_position = Vector3(dest.global_position.x, target.global_position.y, dest.global_position.z)
		target.velocity = Vector3.ZERO
		_refresh_tile_ray(target)
	var leftover: int = 0
	if hit_gap or (hit_body != null and hit_body != caster):
		leftover = SpellShape.leftover_after_push(distance, walked)
	if leftover > 0:
		var dmg: int = SpellShape.collision_damage(leftover, per_tile, caster.stats.strength)
		if dmg > 0:
			target.stats.apply_damage(dmg, target.res)
			CombatFloatText.show_damage(target, dmg, false, SpellResource.DamageType.PHYSICAL)
			BattleJournal.add_damage(target.stats.get_display_name(), dmg, SpellResource.DamageType.PHYSICAL, "obstacle")


static func convert_pawn(caster: TacticsPawn, target: TacticsPawn) -> void:
	if caster == null or target == null or target == caster:
		return
	if not target.is_alive():
		return
	var caster_side: Node = caster.get_parent()
	if caster_side == null:
		return
	convert_to_side(target, caster_side)


static func convert_to_side(target: TacticsPawn, new_parent: Node) -> void:
	if target == null or new_parent == null or not target.is_alive():
		return
	if target.get_parent() == new_parent:
		return
	target.reparent(new_parent, true)
	target.res.converted = true
	CombatFloatText.show_status(target, "Reversi", CombatFloatText.COLOR_DEBUFF)
	BattleJournal.add_convert(target.stats.get_display_name())


static func _swap_pawns(a: TacticsPawn, b: TacticsPawn) -> void:
	var tile_a: TacticsTile = a.get_tile()
	var tile_b: TacticsTile = b.get_tile()
	if tile_a == null or tile_b == null:
		return
	var ya: float = a.global_position.y
	var yb: float = b.global_position.y
	a.global_position = Vector3(tile_b.global_position.x, ya, tile_b.global_position.z)
	b.global_position = Vector3(tile_a.global_position.x, yb, tile_a.global_position.z)
	a.velocity = Vector3.ZERO
	b.velocity = Vector3.ZERO
	_refresh_tile_ray(a)
	_refresh_tile_ray(b)
	CombatFloatText.show_status(a, "Swap", CombatFloatText.COLOR_UTILITY)
	CombatFloatText.show_status(b, "Swap", CombatFloatText.COLOR_UTILITY)


static func _refresh_tile_ray(pawn: TacticsPawn) -> void:
	var ray: RayCast3D = pawn.get_node_or_null("Tile") as RayCast3D
	if ray:
		ray.force_raycast_update()


static func _float_signed(pawn: TacticsPawn, amount: int, stat: String, is_buff: bool) -> void:
	if amount <= 0:
		return
	var sign_text: String = "+" if is_buff else "-"
	var color: Color = CombatFloatText.COLOR_BUFF if is_buff else CombatFloatText.COLOR_DEBUFF
	CombatFloatText.show_status(pawn, "%s%d %s" % [sign_text, amount, stat], color)


static func _index_tiles(tiles_root: Node) -> Dictionary:
	var out: Dictionary = {}
	if tiles_root == null:
		return out
	for node: Node in tiles_root.get_children():
		if node is TacticsTile:
			out[cell_of(node as TacticsTile)] = node
	return out


static func _pawns_in_cells(cells: Array[Vector2i], tile_by_cell: Dictionary) -> Array[TacticsPawn]:
	var out: Array[TacticsPawn] = []
	for cell: Vector2i in cells:
		if not tile_by_cell.has(cell):
			continue
		var tile: TacticsTile = tile_by_cell[cell] as TacticsTile
		var pawn: TacticsPawn = tile.get_tile_occupier() as TacticsPawn
		if pawn and not out.has(pawn):
			out.append(pawn)
	return out


static func _faction_ok(caster: TacticsPawn, target: TacticsPawn, spell: SpellResource) -> bool:
	if spell == null or target == null:
		return false
	if not target.is_alive():
		return false
	match spell.target_type:
		SpellResource.TargetType.SELF_ONLY:
			return target == caster
		SpellResource.TargetType.ENEMIES_ONLY:
			return target.get_parent() != caster.get_parent()
		SpellResource.TargetType.SELF_AND_TEAM:
			return target == caster or target.get_parent() == caster.get_parent()
		SpellResource.TargetType.EVERYONE:
			return true
	return false


static func _add_status(pawn: TacticsPawn, status: Dictionary) -> void:
	pawn.res.statuses.append(status)


static func _status_total(pawn_res: TacticsPawnResource, key: String) -> int:
	if pawn_res == null:
		return 0
	var total: int = 0
	for status: Dictionary in pawn_res.statuses:
		if int(status.get("turns_left", 0)) > 0:
			total += int(status.get(key, 0))
	return total


static func _stats_with_statuses(stats: Stats, pawn_res: TacticsPawnResource) -> Stats:
	var current: Stats = Stats.new()
	current.strength = stats.strength
	current.agility = stats.agility
	current.intelligence = stats.intelligence
	current.crit_rate = effective_crit_rate(stats, pawn_res)
	current.crit_damage = effective_crit_damage(stats, pawn_res)
	current.power = effective_power(stats, pawn_res)
	return current


static func _stats_snapshot(stats: Stats) -> Dictionary:
	return {
		"strength": stats.strength,
		"agility": stats.agility,
		"intelligence": stats.intelligence,
		"crit_rate": 0.0,
		"crit_damage": stats.crit_damage,
		"power": stats.power,
	}


static func _snapshot_to_stats(status: Dictionary) -> Stats:
	var stats: Stats = Stats.new()
	stats.strength = int(status.get("strength", 0))
	stats.agility = int(status.get("agility", 0))
	stats.intelligence = int(status.get("intelligence", 0))
	stats.crit_rate = 0.0
	stats.crit_damage = float(status.get("crit_damage", 0.0))
	stats.power = int(status.get("power", 0))
	return stats
