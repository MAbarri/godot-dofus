extends SceneTree

var _ok := true
var _cycle: DayNightCycle
var _sun: DirectionalLight3D
var _env: Environment
var _moon: DirectionalLight3D


func _initialize() -> void:
	var main := Node.new()
	main.name = "Main"
	root.add_child(main)
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	_env = Environment.new()
	we.environment = _env
	main.add_child(we)
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	_sun = DirectionalLight3D.new()
	_sun.name = "s"
	_sun.shadow_enabled = true
	world.add_child(_sun)
	_cycle = DayNightCycle.new()
	main.add_child(_cycle)
	_cycle.set_time(0.5)
	_moon = world.get_node_or_null("Moon") as DirectionalLight3D
	if _moon == null:
		_moon = _cycle.get_node_or_null("Moon") as DirectionalLight3D
	if _cycle.DAY_LENGTH != 420.0:
		_fail("DAY_LENGTH changed")
	if _moon == null:
		_fail("moon light missing")
		quit(1)
		return
	_check_noon()
	_check_morning()
	_check_sunset()
	_check_night()
	_check_smooth()
	if _ok:
		print("OK  day/night lighting relationships")
		quit(0)
	else:
		quit(1)


func _check_noon() -> void:
	_cycle.set_time(0.5)
	if _sun.light_energy < 1.5:
		_fail("noon sun energy too low: %.3f" % _sun.light_energy)
	if _env.ambient_light_energy > 0.30:
		_fail("noon ambient too high (washes shadows): %.3f" % _env.ambient_light_energy)
	if _sun.light_energy <= _env.ambient_light_energy * 4.0:
		_fail("noon directional does not dominate ambient")
	if absf(_env.tonemap_exposure - 1.0) > 0.08:
		_fail("noon exposure expected ~1.0, got %.3f" % _env.tonemap_exposure)
	if not _sun.shadow_enabled:
		_fail("noon shadows should be on")
	if _sun.shadow_opacity < 0.7:
		_fail("noon shadow opacity too low: %.3f" % _sun.shadow_opacity)
	if _moon.light_energy > 0.05:
		_fail("noon moon should be off: %.3f" % _moon.light_energy)


func _check_morning() -> void:
	_cycle.set_time(0.32)
	if _sun.light_color.r < 0.95 or _sun.light_color.b > 0.75:
		_fail("morning sun should be warm gold: %s" % _sun.light_color)
	if _sun.light_energy < 0.9:
		_fail("morning sun energy too low: %.3f" % _sun.light_energy)


func _check_sunset() -> void:
	_cycle.set_time(0.5)
	var noon_energy: float = _sun.light_energy
	_cycle.set_time(0.75)
	if _sun.light_color.r < 0.85 or _sun.light_color.b > 0.40:
		_fail("sunset sun should be strong orange: %s" % _sun.light_color)
	if _sun.light_energy >= noon_energy:
		_fail("sunset energy should be below noon (%.3f vs %.3f)" % [_sun.light_energy, noon_energy])
	if _sun.light_energy < 0.05:
		_fail("sunset sun faded too far: %.3f" % _sun.light_energy)
	if _env.tonemap_exposure > 1.0:
		_fail("sunset exposure should dip for warmth: %.3f" % _env.tonemap_exposure)
	if _env.adjustment_saturation < 1.12:
		_fail("sunset saturation should punch: %.3f" % _env.adjustment_saturation)


func _check_night() -> void:
	_cycle.set_time(0.0)
	if _sun.light_energy > 0.05:
		_fail("night sun should be nearly off: %.3f" % _sun.light_energy)
	if _sun.shadow_enabled:
		_fail("night sun shadows should be off")
	if _moon.light_energy < 0.50 or _moon.light_energy > 0.75:
		_fail("night moon energy should fill the board: %.3f" % _moon.light_energy)
	if _moon.shadow_enabled:
		_fail("moon must not cast shadows")
	if _env.ambient_light_color.b <= _env.ambient_light_color.r:
		_fail("night ambient should be cool: %s" % _env.ambient_light_color)
	if _env.ambient_light_energy < 0.44 or _env.ambient_light_energy > 0.62:
		_fail("night ambient should keep scene playable: %.3f" % _env.ambient_light_energy)
	if _env.tonemap_exposure < 1.05:
		_fail("night exposure should lift visibility: %.3f" % _env.tonemap_exposure)
	if _env.adjustment_saturation > 1.0:
		_fail("night sat should be cooler/lower: %.3f" % _env.adjustment_saturation)


func _check_smooth() -> void:
	var prev_energy := -1.0
	var t := 0.48
	while t <= 0.52:
		_cycle.set_time(t)
		if prev_energy >= 0.0 and absf(_sun.light_energy - prev_energy) > 0.25:
			_fail("noon energy step too large at %.3f" % t)
		prev_energy = _sun.light_energy
		t += 0.005
	_cycle.set_time(0.38)
	_cycle.skip_forward(0.125)
	if absf(_cycle.time_of_day - fposmod(0.38 + 0.125, 1.0)) > 0.0001:
		_fail("skip_forward changed time progression")


func _fail(msg: String) -> void:
	printerr("FAIL  ", msg)
	_ok = false
