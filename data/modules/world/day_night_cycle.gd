class_name DayNightCycle
extends Node

const DAY_LENGTH := 420.0
const TILE_LIGHT_GROUP := "night_tile_light"
const MOON_COLOR := Color(0.46, 0.58, 0.92)
const MOON_ENERGY := 0.78
const APPLY_INTERVAL := 0.1

var time_of_day: float = 0.38
var world_time: float = 0.38

var _sun_color: Gradient = Gradient.new()
var _sky_color: Gradient = Gradient.new()
var _fog_color: Gradient = Gradient.new()
var _ambient_color: Gradient = Gradient.new()
var _energy: Gradient = Gradient.new()
var _ambient_energy: Gradient = Gradient.new()
var _moon: DirectionalLight3D = null
var _sun: DirectionalLight3D = null
var _apply_accum: float = 0.0
var frozen: bool = false


func _ready() -> void:
	_sun_color.offsets = PackedFloat32Array([0.0, 0.18, 0.25, 0.38, 0.5, 0.62, 0.75, 0.84, 1.0])
	_sun_color.colors = PackedColorArray([
		Color(0.28, 0.36, 0.62),
		Color(0.48, 0.40, 0.58),
		Color(1.0, 0.78, 0.58),
		Color(1.0, 0.96, 0.90),
		Color(1.0, 0.98, 0.94),
		Color(1.0, 0.94, 0.86),
		Color(1.0, 0.74, 0.56),
		Color(0.42, 0.32, 0.50),
		Color(0.28, 0.36, 0.62),
	])
	_sky_color.offsets = PackedFloat32Array([0.0, 0.20, 0.25, 0.32, 0.5, 0.68, 0.75, 0.82, 1.0])
	_sky_color.colors = PackedColorArray([
		Color(0.16, 0.18, 0.26),
		Color(0.32, 0.34, 0.42),
		Color(0.78, 0.68, 0.64),
		Color(0.74, 0.78, 0.84),
		Color(0.76, 0.80, 0.86),
		Color(0.74, 0.77, 0.82),
		Color(0.76, 0.64, 0.60),
		Color(0.34, 0.34, 0.42),
		Color(0.16, 0.18, 0.26),
	])
	_fog_color.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	_fog_color.colors = PackedColorArray([
		Color(0.20, 0.22, 0.30),
		Color(0.72, 0.66, 0.62),
		Color(0.76, 0.80, 0.84),
		Color(0.72, 0.64, 0.60),
		Color(0.20, 0.22, 0.30),
	])
	_ambient_color.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	_ambient_color.colors = PackedColorArray([
		Color(0.36, 0.40, 0.52),
		Color(0.62, 0.62, 0.66),
		Color(0.68, 0.72, 0.76),
		Color(0.62, 0.60, 0.62),
		Color(0.36, 0.40, 0.52),
	])
	_energy.offsets = PackedFloat32Array([0.0, 0.2, 0.28, 0.5, 0.72, 0.82, 1.0])
	_energy.colors = PackedColorArray([
		Color(0.18, 0.18, 0.18),
		Color(0.28, 0.28, 0.28),
		Color(0.85, 0.85, 0.85),
		Color(1.0, 1.0, 1.0),
		Color(0.8, 0.8, 0.8),
		Color(0.26, 0.26, 0.26),
		Color(0.18, 0.18, 0.18),
	])
	_ambient_energy.offsets = PackedFloat32Array([0.0, 0.28, 0.5, 0.75, 1.0])
	_ambient_energy.colors = PackedColorArray([
		Color(0.38, 0.38, 0.38),
		Color(0.42, 0.42, 0.42),
		Color(0.55, 0.55, 0.55),
		Color(0.4, 0.4, 0.4),
		Color(0.38, 0.38, 0.38),
	])
	_moon = DirectionalLight3D.new()
	_moon.name = "Moon"
	_moon.shadow_enabled = false
	_moon.light_specular = 0.18
	_moon.light_color = MOON_COLOR
	_moon.light_energy = 0.0
	var world: Node = get_parent().get_node_or_null("World")
	if world:
		world.add_child(_moon)
	else:
		add_child(_moon)
	_apply()


func set_time(value: float) -> void:
	time_of_day = fposmod(value, 1.0)
	world_time = time_of_day
	refresh()


func set_world_time(value: float) -> void:
	world_time = maxf(0.0, value)
	time_of_day = fposmod(world_time, 1.0)
	refresh()


func skip_forward(fraction: float = 0.125) -> void:
	world_time += fraction
	time_of_day = fposmod(world_time, 1.0)
	refresh()


func refresh() -> void:
	_sun = null
	_apply()


func _process(delta: float) -> void:
	if frozen or _tuner_open():
		return
	world_time += delta / DAY_LENGTH
	time_of_day = fposmod(world_time, 1.0)
	_apply_accum += delta
	if _apply_accum < APPLY_INTERVAL:
		return
	_apply_accum = 0.0
	_apply()


func _apply() -> void:
	var light: DirectionalLight3D = _find_light()
	var env: Environment = _find_env()
	var elev: float = sin((time_of_day - 0.25) * TAU)
	var yaw: float = time_of_day * 360.0 - 90.0
	var pitch: float = -lerpf(8.0, 62.0, clampf(elev, 0.0, 1.0))
	if elev < 0.0:
		pitch = lerpf(8.0, 28.0, clampf(-elev, 0.0, 1.0))
		yaw += 180.0
	var sun_vis: float = smoothstep(-0.06, 0.20, elev)
	var night: float = 1.0 - smoothstep(-0.04, 0.22, elev)
	var lantern: float = 1.0 - smoothstep(0.02, 0.30, elev)
	if light:
		light.rotation_degrees = Vector3(pitch, yaw, 0.0)
		light.light_color = _sun_color.sample(time_of_day)
		light.light_energy = lerpf(0.2, 1.75, _energy.sample(time_of_day).r) * sun_vis
	if _moon:
		_moon.rotation_degrees = Vector3(-52.0, yaw + 180.0, 0.0)
		_moon.light_color = MOON_COLOR
		_moon.light_energy = MOON_ENERGY * night
	if env:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.background_color = _sky_color.sample(time_of_day)
		env.ambient_light_color = _ambient_color.sample(time_of_day)
		env.ambient_light_energy = lerpf(0.36, 0.55, _ambient_energy.sample(time_of_day).r)
		env.fog_light_color = _fog_color.sample(time_of_day)
		env.fog_light_energy = lerpf(0.55, 1.0, clampf(elev * 0.5 + 0.5, 0.0, 1.0))
	_apply_tile_lights(lantern)
	_apply_water(night)


func _apply_water(night: float) -> void:
	var mat: ShaderMaterial = ProceduralTacticsArena.get_shared_water_material()
	if mat:
		mat.set_shader_parameter("night_amount", night)


func _apply_tile_lights(amount: float) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var on: bool = amount > 0.04
	for node: Node in tree.get_nodes_in_group(TILE_LIGHT_GROUP):
		var omni: OmniLight3D = node as OmniLight3D
		if omni == null:
			continue
		var base: float = float(omni.get_meta("base_energy", omni.light_energy))
		omni.visible = on
		omni.light_energy = base * amount if on else 0.0


func _find_light() -> DirectionalLight3D:
	if is_instance_valid(_sun) and _sun.is_inside_tree() and not _sun.is_queued_for_deletion():
		return _sun
	_sun = null
	var world: Node = get_parent().get_node_or_null("World")
	if world == null:
		return null
	var lights: Array[Node] = world.find_children("*", "DirectionalLight3D", true, false)
	for node: Node in lights:
		if node == _moon or node.name == "Moon":
			continue
		if node.is_queued_for_deletion():
			continue
		_sun = node as DirectionalLight3D
		return _sun
	return null


func _find_env() -> Environment:
	var we: WorldEnvironment = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we:
		return we.environment
	return null


func _tuner_open() -> bool:
	var tuner: Node = get_tree().root.find_child("LightingTuner", true, false)
	return tuner is CanvasItem and (tuner as CanvasItem).visible
