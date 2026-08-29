extends SceneTree

func _init() -> void:
	var ok: bool = true
	ok = _test_range() and ok
	ok = _test_shapes() and ok
	ok = _test_collision() and ok
	ok = _test_legacy_effects() and ok
	ok = _test_poison_tick() and ok
	ok = _test_stun_and_range_buff() and ok
	ok = _test_composed_effects() and ok
	ok = _test_empty_origin() and ok
	ok = _test_class_kits() and ok
	ok = _test_domi_reversi() and ok
	ok = _test_spell_cooldown() and ok
	ok = _test_scripts_parse() and ok
	if ok:
		print("\nAll spell-system tests PASSED")
		quit(0)
	else:
		printerr("\nSome spell-system tests FAILED")
		quit(1)


func _test_range() -> bool:
	var spell: SpellResource = SpellResource.new()
	spell.min_range = 1
	spell.max_range = 4
	spell.uses_caster_range = false
	if spell.get_effective_max_range(3) != 4:
		printerr("FAIL fixed range should ignore caster range")
		return false
	spell.uses_caster_range = true
	if spell.get_effective_max_range(2) != 6:
		printerr("FAIL scaled range 4+2")
		return false
	if spell.get_effective_max_range(-10) != 1:
		printerr("FAIL scaled range clamped to min")
		return false
	var stats: Stats = Stats.new()
	stats.cast_range = 2
	var res: TacticsPawnResource = TacticsPawnResource.new()
	res.statuses = [{"kind": "range", "range_delta": 1, "turns_left": 2}]
	if SpellResolver.effective_cast_range(stats, res) != 3:
		printerr("FAIL effective_cast_range with buff")
		stats.free()
		return false
	print("OK  range scaling")
	stats.free()
	return true


func _test_shapes() -> bool:
	var origin: Vector2i = Vector2i(5, 5)
	var east: Vector2i = Vector2i(1, 0)
	var box: Array[Vector2i] = SpellShape.cells(origin, east, SpellShape.Type.BOX, 1)
	if box.size() != 9:
		printerr("FAIL box radius 1 size ", box.size())
		return false
	var line: Array[Vector2i] = SpellShape.cells(origin, east, SpellShape.Type.LINE, 3)
	if not line.has(Vector2i(8, 5)) or line.size() != 4:
		printerr("FAIL line ", line)
		return false
	var cross: Array[Vector2i] = SpellShape.cells(origin, east, SpellShape.Type.CROSS, 1)
	if cross.size() != 5:
		printerr("FAIL cross ", cross.size())
		return false
	var ring: Array[Vector2i] = SpellShape.cells(origin, east, SpellShape.Type.RING, 2, 2)
	if ring.has(origin):
		printerr("FAIL ring should exclude center when inner=2 outer=2... wait cheb 0 < inner 2")
	if ring.has(origin):
		printerr("FAIL ring contains origin")
		return false
	var custom: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1)]
	var rotated: Array[Vector2i] = SpellShape.cells(origin, Vector2i(0, 1), SpellShape.Type.CUSTOM, 0, 0, custom)
	if not rotated.has(Vector2i(5, 6)) or not rotated.has(Vector2i(4, 6)):
		printerr("FAIL custom rotate south ", rotated)
		return false
	print("OK  shapes")
	return true


func _test_collision() -> bool:
	if SpellShape.leftover_after_push(4, 2) != 2:
		printerr("FAIL leftover")
		return false
	var dmg: int = SpellShape.collision_damage(2, 1, 50)
	if dmg != 3:
		printerr("FAIL collision 2*1*(1.5)=3 got ", dmg)
		return false
	print("OK  collision leftover")
	return true


func _test_legacy_effects() -> bool:
	var spell: SpellResource = SpellResource.new()
	spell.effect_type = SpellResource.EffectType.DAMAGE
	spell.damage = 12
	spell.life_steal_amount = 3
	var effects: Array[SpellEffect] = spell.get_effects()
	if effects.size() != 1 or effects[0].kind != SpellEffect.Kind.DAMAGE or effects[0].amount != 12:
		printerr("FAIL legacy damage effect")
		return false
	if not spell.has_kind(SpellEffect.Kind.DAMAGE):
		printerr("FAIL has_kind damage")
		return false
	print("OK  legacy effects")
	return true


func _test_poison_tick() -> bool:
	var attacker: Stats = Stats.new()
	attacker.intelligence = 20
	attacker.crit_rate = 100.0
	var defender: Stats = Stats.new()
	defender.base_max_health = 200
	defender.max_health = 200
	defender.curr_health = 200
	defender.resist_fire = 0.0
	var pawn_res: TacticsPawnResource = TacticsPawnResource.new()
	pawn_res.statuses = [{
		"kind": "poison",
		"amount": 100,
		"damage_type": SpellResource.DamageType.FIRE,
		"turns_left": 1,
		"strength": attacker.strength,
		"agility": attacker.agility,
		"intelligence": attacker.intelligence,
		"crit_damage": attacker.crit_damage,
	}]
	var tick: Dictionary = SpellResolver.tick_statuses(defender, pawn_res)
	var expected: Dictionary = CombatFormula.resolve_damage(attacker, defender, 100, SpellResource.DamageType.FIRE, null, false)
	if int(tick["dot"]) != int(expected["amount"]):
		printerr("FAIL poison tick ", tick, " expected ", expected)
		attacker.free()
		defender.free()
		return false
	if bool(expected["crit"]):
		printerr("FAIL poison should not request crit in expected helper")
	if pawn_res.statuses.size() != 0:
		printerr("FAIL poison should expire after 1 turn")
		attacker.free()
		defender.free()
		return false
	print("OK  poison tick")
	attacker.free()
	defender.free()
	return true


func _test_stun_and_range_buff() -> bool:
	var stats: Stats = Stats.new()
	stats.cast_range = 1
	stats.power = 5
	stats.crit_rate = 10.0
	stats.crit_damage = 50.0
	var pawn_res: TacticsPawnResource = TacticsPawnResource.new()
	pawn_res.statuses = [
		{"kind": "stun", "turns_left": 1},
		{"kind": "range", "range_delta": 2, "turns_left": 1},
		{"kind": "power", "power_delta": 20, "turns_left": 1},
		{"kind": "crit_rate", "crit_rate_delta": 15, "turns_left": 1},
		{"kind": "crit_damage", "crit_damage_delta": -10, "turns_left": 1},
	]
	if SpellResolver.effective_cast_range(stats, pawn_res) != 3:
		printerr("FAIL range buff before tick")
		stats.free()
		return false
	if SpellResolver.effective_power(stats, pawn_res) != 25:
		printerr("FAIL power buff before tick")
		stats.free()
		return false
	if not is_equal_approx(SpellResolver.effective_crit_rate(stats, pawn_res), 25.0):
		printerr("FAIL crit rate buff before tick")
		stats.free()
		return false
	if not is_equal_approx(SpellResolver.effective_crit_damage(stats, pawn_res), 40.0):
		printerr("FAIL crit damage debuff before tick")
		stats.free()
		return false
	var tick: Dictionary = SpellResolver.tick_statuses(stats, pawn_res)
	if not bool(tick["skipped"]):
		printerr("FAIL stun skip")
		stats.free()
		return false
	if pawn_res.statuses.size() != 0:
		printerr("FAIL statuses should expire")
		stats.free()
		return false
	print("OK  stun + range buff")
	stats.free()
	return true


func _test_composed_effects() -> bool:
	var spell: SpellResource = SpellResource.new()
	spell.effect_type = SpellResource.EffectType.DAMAGE
	spell.damage = 5
	var dmg: SpellEffect = SpellEffect.new()
	dmg.kind = SpellEffect.Kind.DAMAGE
	dmg.amount = 9
	var poison: SpellEffect = SpellEffect.new()
	poison.kind = SpellEffect.Kind.POISON
	poison.amount = 3
	spell.effects = [dmg, poison]
	if spell.get_effects().size() != 2:
		printerr("FAIL composed size ", spell.get_effects().size())
		return false
	if not spell.has_kind(SpellEffect.Kind.POISON):
		printerr("FAIL composed poison")
		return false
	if spell.primary_power() != 9:
		printerr("FAIL primary power ", spell.primary_power())
		return false
	print("OK  composed effects")
	return true


func _test_empty_origin() -> bool:
	var spell: SpellResource = SpellResource.new()
	if spell.allows_empty_origin():
		printerr("FAIL single origin should be occupied")
		return false
	spell.shape = SpellShape.Type.BOX
	if not spell.allows_empty_origin():
		printerr("FAIL box origin may be empty")
		return false
	print("OK  empty origin")
	return true


func _test_class_kits() -> bool:
	var hero_ids: Array[String] = ["knight", "cleric", "archer", "chemist"]
	var required: Array[SpellEffect.Kind] = [
		SpellEffect.Kind.DAMAGE,
		SpellEffect.Kind.HEAL,
		SpellEffect.Kind.SHIELD,
		SpellEffect.Kind.PUSH,
		SpellEffect.Kind.PULL,
		SpellEffect.Kind.SWAP,
		SpellEffect.Kind.AP,
		SpellEffect.Kind.MP,
		SpellEffect.Kind.RANGE_BUFF,
		SpellEffect.Kind.RANGE_DEBUFF,
		SpellEffect.Kind.POISON,
		SpellEffect.Kind.STUN,
		SpellEffect.Kind.REFLECT,
		SpellEffect.Kind.POWER_BUFF,
		SpellEffect.Kind.POWER_DEBUFF,
		SpellEffect.Kind.CRIT_RATE_BUFF,
		SpellEffect.Kind.CRIT_RATE_DEBUFF,
		SpellEffect.Kind.CRIT_DAMAGE_BUFF,
		SpellEffect.Kind.CRIT_DAMAGE_DEBUFF,
	]
	for hero_id: String in hero_ids:
		var stats: StatsResource = load("res://data/models/world/stats/hero/%s.tres" % hero_id)
		if stats == null or stats.spells.size() != 20:
			printerr("FAIL class kit ", hero_id)
			return false
		var kinds: Dictionary = {}
		for spell: SpellResource in stats.spells:
			for effect: SpellEffect in spell.get_effects():
				kinds[effect.kind] = true
		for kind: SpellEffect.Kind in required:
			if not kinds.has(kind):
				printerr("FAIL missing class-kit effect ", hero_id, " ", kind)
				return false
	print("OK  class kits cover all effects")
	return true


func _test_domi_reversi() -> bool:
	var spell: SpellResource = load("res://data/models/world/spells/domi_reversi.tres")
	if spell == null:
		printerr("FAIL load Domi Reversi")
		return false
	if spell.spell_name != "Domi Reversi":
		printerr("FAIL Domi Reversi name")
		return false
	if spell.target_type != SpellResource.TargetType.ENEMIES_ONLY:
		printerr("FAIL Domi Reversi target type")
		return false
	if not spell.has_kind(SpellEffect.Kind.CONVERT):
		printerr("FAIL Domi Reversi missing CONVERT")
		return false
	if spell.describe_effects() != "Convert":
		printerr("FAIL Domi Reversi describe ", spell.describe_effects())
		return false
	if spell.cooldown_turns != 2:
		printerr("FAIL Domi Reversi cooldown ", spell.cooldown_turns)
		return false
	print("OK  Domi Reversi")
	return true


func _test_spell_cooldown() -> bool:
	var pawn_res: TacticsPawnResource = TacticsPawnResource.new()
	var stats: Stats = Stats.new()
	stats.ap_max = 20
	stats.mp_max = 4
	pawn_res.reset_turn(stats)
	var spell: SpellResource = SpellResource.new()
	spell.ap_cost = 1
	spell.max_casts_per_turn = 2
	spell.cooldown_turns = 2
	if not pawn_res.can_cast_spell(spell):
		printerr("FAIL cooldown start should be ready")
		stats.free()
		return false
	pawn_res.spend_spell(spell)
	if pawn_res.get_spell_cooldown(spell) != 2:
		printerr("FAIL cooldown after cast ", pawn_res.get_spell_cooldown(spell))
		stats.free()
		return false
	if pawn_res.can_cast_spell(spell):
		printerr("FAIL cooldown should block recast")
		stats.free()
		return false
	pawn_res.reset_turn(stats)
	if pawn_res.get_spell_cooldown(spell) != 1:
		printerr("FAIL cooldown after 1 turn ", pawn_res.get_spell_cooldown(spell))
		stats.free()
		return false
	if pawn_res.can_cast_spell(spell):
		printerr("FAIL cooldown still active after 1 turn")
		stats.free()
		return false
	pawn_res.reset_turn(stats)
	if pawn_res.get_spell_cooldown(spell) != 0:
		printerr("FAIL cooldown after 2 turns ", pawn_res.get_spell_cooldown(spell))
		stats.free()
		return false
	if not pawn_res.can_cast_spell(spell):
		printerr("FAIL cooldown should be ready after 2 turns")
		stats.free()
		return false
	print("OK  spell cooldown")
	stats.free()
	return true


func _test_scripts_parse() -> bool:
	var paths: Array[String] = [
		"res://data/models/view/control/tactics/service/selection.gd",
		"res://data/models/world/combat/arena/service/service.gd",
		"res://data/modules/tactics/level/pawn/pawn.gd",
		"res://data/models/world/combat/participant/opponent_service/oppnt_serv.gd",
		"res://data/modules/tactics/controls/controls.gd",
		"res://data/modules/tactics/controls/inventory_panel.gd",
		"res://data/modules/tactics/controls/hero_spells_panel.gd",
		"res://data/models/world/hotbar/hotbar_serv.gd",
		"res://data/models/world/spells/spell_resolver.gd",
	]
	for path: String in paths:
		var loaded: Resource = load(path)
		if loaded == null:
			printerr("FAIL parse ", path)
			return false
	print("OK  scripts parse")
	return true
