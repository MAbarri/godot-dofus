extends SceneTree

var _frames := 0
var _cycle: DayNightCycle


func _initialize() -> void:
	var shader: Shader = load("res://data/shaders/terrain.gdshader")
	if shader == null:
		printerr("FAIL  terrain.gdshader failed to load")
		quit(1)
		return
	var code: String = FileAccess.get_file_as_string("res://data/shaders/terrain.gdshader")
	if not code.contains("cloud_shadow_amount") or not code.contains("cloud_sun_dir"):
		printerr("FAIL  terrain shader missing cloud shadows")
		quit(1)
		return
	var main := Node.new()
	main.name = "Main"
	root.add_child(main)
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = Environment.new()
	main.add_child(we)
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "s"
	world.add_child(sun)
	_cycle = DayNightCycle.new()
	main.add_child(_cycle)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	var mat: ShaderMaterial = ProceduralTacticsArena.get_shared_terrain_material()
	if mat == null:
		printerr("FAIL  terrain material missing")
		quit(1)
		return true
	_cycle.set_time(0.5)
	var day: Variant = mat.get_shader_parameter("cloud_shadow_amount")
	if not (day is float) or day < 0.7:
		printerr("FAIL  midday floor should get cloud shadows: %s" % str(day))
		quit(1)
		return true
	_cycle.set_time(0.0)
	day = mat.get_shader_parameter("cloud_shadow_amount")
	if not (day is float) or day > 0.08:
		printerr("FAIL  night should hide floor cloud shadows: %s" % str(day))
		quit(1)
		return true
	print("OK  daytime cloud shadows")
	quit(0)
	return true
