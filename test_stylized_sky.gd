extends SceneTree

var _frames := 0
var _env: Environment
var _cycle: DayNightCycle
var _cam: Camera3D
var _mat: ShaderMaterial


func _initialize() -> void:
	var shader: Shader = load("res://data/shaders/stylized_sky.gdshader")
	if shader == null:
		printerr("FAIL  stylized_sky.gdshader failed to load")
		quit(1)
		return
	var sky: Sky = load("res://data/models/world/sky/stylized_sky.tres")
	if sky == null:
		printerr("FAIL  stylized_sky.tres failed to load")
		quit(1)
		return
	if sky.process_mode != Sky.PROCESS_MODE_REALTIME:
		printerr("FAIL  sky process_mode must be REALTIME for animated clouds")
		quit(1)
		return
	if sky.radiance_size != Sky.RADIANCE_SIZE_256:
		printerr("FAIL  realtime sky requires radiance_size 256")
		quit(1)
		return
	var mat := sky.sky_material as ShaderMaterial
	if mat == null or mat.shader != shader:
		printerr("FAIL  sky material is not the stylized shader")
		quit(1)
		return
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
	var sun := DirectionalLight3D.new()
	sun.name = "s"
	world.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 80.0
	main.add_child(_cam)
	_cam.make_current()
	_cycle = DayNightCycle.new()
	main.add_child(_cycle)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	_cycle.set_time(0.5)
	if _env.background_mode != Environment.BG_SKY:
		printerr("FAIL  background_mode is not BG_SKY: %d" % _env.background_mode)
		quit(1)
		return true
	if _env.sky == null:
		printerr("FAIL  environment sky missing")
		quit(1)
		return true
	if _env.fog_sky_affect > 0.0001:
		printerr("FAIL  fog must not tint the sky")
		quit(1)
		return true
	if _env.ambient_light_source != Environment.AMBIENT_SOURCE_COLOR:
		printerr("FAIL  ambient must stay COLOR, not sky")
		quit(1)
		return true
	_mat = _env.sky.sky_material as ShaderMaterial
	_cam.fov = 80.0
	_cycle.set_time(0.5)
	var amount: float = _mat.get_shader_parameter("cloud_amount")
	if amount < 0.7:
		printerr("FAIL  zoomed-out FOV should show clouds: %.3f" % amount)
		quit(1)
		return true
	var top: Color = _mat.get_shader_parameter("sky_top")
	var horizon: Color = _mat.get_shader_parameter("sky_horizon")
	if horizon.get_luminance() <= top.get_luminance():
		printerr("FAIL  horizon should be lighter than zenith")
		quit(1)
		return true
	_cam.fov = 22.0
	_cycle.set_time(0.5)
	amount = _mat.get_shader_parameter("cloud_amount")
	if amount > 0.05:
		printerr("FAIL  close zoom should fade clouds: %.3f" % amount)
		quit(1)
		return true
	print("OK  stylized sky + drifting clouds")
	quit(0)
	return true
