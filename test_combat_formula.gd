extends SceneTree

func _initialize() -> void:
	var ok := true
	var attacker := Stats.new()
	attacker.strength = 10
	attacker.agility = 10
	attacker.intelligence = 20
	attacker.crit_rate = 0.0
	attacker.crit_damage = 50.0
	attacker.power = 0
	var defender := Stats.new()
	defender.strength = 10
	defender.agility = 0
	defender.intelligence = 0
	defender.resist_physical = 0.0
	defender.resist_earth = 0.0
	defender.resist_fire = 0.0

	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var phys: Dictionary = CombatFormula.resolve_damage(
		attacker, defender, 100, SpellResource.DamageType.PHYSICAL, rng)
	if int(phys["amount"]) != 235 or bool(phys["crit"]):
		printerr("FAIL physical: ", phys)
		ok = false
	else:
		print("OK  physical 100 -> 235")

	var earth: Dictionary = CombatFormula.resolve_damage(
		attacker, defender, 100, SpellResource.DamageType.EARTH, rng)
	if int(earth["amount"]) != 216:
		printerr("FAIL earth: ", earth)
		ok = false
	else:
		print("OK  earth 100 -> 216")

	var fire: Dictionary = CombatFormula.resolve_damage(
		attacker, defender, 100, SpellResource.DamageType.FIRE, rng)
	if int(fire["amount"]) != 240:
		printerr("FAIL fire: ", fire)
		ok = false
	else:
		print("OK  fire 100 -> 240")

	attacker.power = 50
	var powered: Dictionary = CombatFormula.resolve_damage(
		attacker, defender, 100, SpellResource.DamageType.FIRE, rng)
	if int(powered["amount"]) != 360:
		printerr("FAIL power 50: ", powered)
		ok = false
	else:
		print("OK  power 50 -> 1.5x damage")

	if CombatFormula.max_health_from(100, 50) != 450:
		printerr("FAIL max_health_from")
		ok = false
	else:
		print("OK  vitality 50 -> 450 HP")

	if CombatFormula.max_health_from(100, 0, 10) != 390:
		printerr("FAIL hp per level")
		ok = false
	else:
		print("OK  level 10 +0 vit -> 390 HP")

	if CombatFormula.resist_percent(defender, SpellResource.DamageType.PHYSICAL) != 2.0:
		printerr("FAIL resist 4:1")
		ok = false
	else:
		print("OK  10 str -> 2% physical resist")

	if not is_equal_approx(CombatFormula.xp_multiplier(25), 1.25):
		printerr("FAIL xp_multiplier")
		ok = false
	else:
		print("OK  wisdom 25 -> 1.25x XP")

	attacker.free()
	defender.free()
	if ok:
		print("\nAll CombatFormula tests PASSED")
		quit(0)
	else:
		printerr("\nSome CombatFormula tests FAILED")
		quit(1)
