class_name DayNightCycle
extends Node

const DAY_LENGTH := 420.0
const TILE_LIGHT_GROUP := "night_tile_light"
const MOON_COLOR := Color(0.68, 0.80, 1.0)
const MOON_ENERGY := 0.62
const APPLY_INTERVAL := 0.1
const SUN_ENERGY_PEAK := 1.82
const SUN_SHADOW_DISTANCE := 32.0
const _AO_OVERLAY := preload("res://data/modules/world/ao_contact.gd")
const _SKY := preload("res://data/models/world/sky/stylized_sky.tres")

var time_of_day: float = 0.38
var world_time: float = 0.38

var _sun_color: Gradient = Gradient.new()
var _sky_color: Gradient = Gradient.new()
var _fog_color: Gradient = Gradient.new()
var _ambient_color: Gradient = Gradient.new()
var _energy: Gradient = Gradient.new()
var _ambient_energy: Gradient = Gradient.new()
var _exposure: Gradient = Gradient.new()
var _grade_sat: Gradient = Gradient.new()
var _grade_contrast: Gradient = Gradient.new()
var _moon: DirectionalLight3D = null
var _sun: DirectionalLight3D = null
var _apply_accum: float = 0.0
var _setup_done: bool = false
var frozen: bool = false


func _ready() -> void:
	_setup()
	_apply()


func _setup() -> void:
	if _setup_done:
		return
	_setup_done = true
	_sun_color.offsets = PackedFloat32Array([0.0, 0.18, 0.25, 0.32, 0.42, 0.5, 0.62, 0.71, 0.75, 0.82, 1.0])
	_sun_color.colors = PackedColorArray([
		Color(0.32, 0.38, 0.62),
		Color(0.62, 0.42, 0.48),
		Color(1.0, 0.72, 0.42),
		Color(1.0, 0.86, 0.62),
		Color(1.0, 0.94, 0.82),
		Color(1.0, 0.97, 0.90),
		Color(1.0, 0.90, 0.72),
		Color(1.0, 0.62, 0.32),
		Color(1.0, 0.48, 0.22),
		Color(0.48, 0.32, 0.46),
		Color(0.32, 0.38, 0.62),
	])
	_sky_color.offsets = PackedFloat32Array([0.0, 0.20, 0.25, 0.32, 0.5, 0.68, 0.75, 0.82, 1.0])
	_sky_color.colors = PackedColorArray([
		Color(0.10, 0.12, 0.20),
		Color(0.34, 0.30, 0.40),
		Color(0.82, 0.58, 0.48),
		Color(0.68, 0.78, 0.90),
		Color(0.60, 0.78, 0.92),
		Color(0.70, 0.74, 0.84),
		Color(0.82, 0.42, 0.30),
		Color(0.28, 0.26, 0.36),
		Color(0.10, 0.12, 0.20),
	])
	_fog_color.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.72, 0.75, 1.0])
	_fog_color.colors = PackedColorArray([
		Color(0.12, 0.15, 0.24),
		Color(0.78, 0.60, 0.50),
		Color(0.72, 0.80, 0.88),
		Color(0.84, 0.52, 0.36),
		Color(0.80, 0.42, 0.32),
		Color(0.12, 0.15, 0.24),
	])
	_ambient_color.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.72, 0.75, 1.0])
	_ambient_color.colors = PackedColorArray([
		Color(0.36, 0.46, 0.68),
		Color(0.68, 0.52, 0.44),
		Color(0.52, 0.66, 0.86),
		Color(0.64, 0.44, 0.34),
		Color(0.58, 0.36, 0.30),
		Color(0.36, 0.46, 0.68),
	])
	_energy.offsets = PackedFloat32Array([0.0, 0.20, 0.25, 0.32, 0.5, 0.62, 0.71, 0.75, 0.82, 1.0])
	_energy.colors = PackedColorArray([
		Color(0.0, 0.0, 0.0),
		Color(0.08, 0.08, 0.08),
		Color(0.62, 0.62, 0.62),
		Color(0.78, 0.78, 0.78),
		Color(1.0, 1.0, 1.0),
		Color(0.90, 0.90, 0.90),
		Color(0.70, 0.70, 0.70),
		Color(0.55, 0.55, 0.55),
		Color(0.10, 0.10, 0.10),
		Color(0.0, 0.0, 0.0),
	])
	_ambient_energy.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.72, 0.75, 1.0])
	_ambient_energy.colors = PackedColorArray([
		Color(0.52, 0.52, 0.52),
		Color(0.26, 0.26, 0.26),
		Color(0.22, 0.22, 0.22),
		Color(0.28, 0.28, 0.28),
		Color(0.30, 0.30, 0.30),
		Color(0.52, 0.52, 0.52),
	])
	_exposure.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.72, 0.78, 1.0])
	_exposure.colors = PackedColorArray([
		Color(1.18, 1.18, 1.18),
		Color(0.98, 0.98, 0.98),
		Color(1.00, 1.00, 1.00),
		Color(0.90, 0.90, 0.90),
		Color(1.04, 1.04, 1.04),
		Color(1.18, 1.18, 1.18),
	])
	_grade_sat.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	_grade_sat.colors = PackedColorArray([
		Color(0.90, 0.90, 0.90),
		Color(1.10, 1.10, 1.10),
		Color(1.14, 1.14, 1.14),
		Color(1.22, 1.22, 1.22),
		Color(0.90, 0.90, 0.90),
	])
	_grade_contrast.offsets = PackedFloat32Array([0.0, 0.5, 0.75, 1.0])
	_grade_contrast.colors = PackedColorArray([
		Color(1.06, 1.06, 1.06),
		Color(1.10, 1.10, 1.10),
		Color(1.14, 1.14, 1.14),
		Color(1.06, 1.06, 1.06),
	])
	_moon = DirectionalLight3D.new()
	_moon.name = "Moon"
	_moon.shadow_enabled = false
	_moon.light_specular = 0.08
	_moon.light_color = MOON_COLOR
	_moon.light_energy = 0.0
	_moon.light_indirect_energy = 0.0
	var world: Node = get_parent().get_node_or_null("World")
	if world:
		world.add_child(_moon)
	else:
		add_child(_moon)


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
	if _tuner_open():
		return
	if frozen:
		_sync_cloud_amount()
		return
	world_time += delta / DAY_LENGTH
	time_of_day = fposmod(world_time, 1.0)
	var factors: Dictionary = _time_factors()
	_apply_sun_moon_env(factors)
	_apply_water(factors.night)
	_apply_landscape(factors)
	_apply_accum += delta
	if _apply_accum < APPLY_INTERVAL:
		return
	_apply_accum = 0.0
	_apply_tile_lights(factors.lantern)


func _apply() -> void:
	_setup()
	var factors: Dictionary = _time_factors()
	_apply_sun_moon_env(factors)
	_apply_tile_lights(factors.lantern)
	_apply_water(factors.night)
	_apply_landscape(factors)


func _time_factors() -> Dictionary:
	var elev: float = sin((time_of_day - 0.25) * TAU)
	var yaw: float = time_of_day * 360.0 - 90.0
	var pitch: float = -lerpf(8.0, 62.0, clampf(elev, 0.0, 1.0))
	if elev < 0.0:
		pitch = lerpf(8.0, 28.0, clampf(-elev, 0.0, 1.0))
		yaw += 180.0
	return {
		"elev": elev,
		"yaw": yaw,
		"pitch": pitch,
		"sun_vis": smoothstep(-0.06, 0.20, elev),
		"night": 1.0 - smoothstep(-0.04, 0.22, elev),
		"lantern": 1.0 - smoothstep(0.02, 0.30, elev),
	}


func _apply_sun_moon_env(factors: Dictionary) -> void:
	var light: DirectionalLight3D = _find_light()
	var env: Environment = _find_env()
	var sun_vis: float = factors.sun_vis
	var night: float = factors.night
	if light:
		_configure_sun(light)
		light.rotation_degrees = Vector3(factors.pitch, factors.yaw, 0.0)
		light.light_color = _sun_color.sample(time_of_day)
		light.light_energy = SUN_ENERGY_PEAK * _energy.sample(time_of_day).r * sun_vis
		light.light_specular = lerpf(0.12, 0.40, sun_vis)
		light.light_angular_distance = lerpf(1.35, 0.75, sun_vis)
		light.shadow_enabled = sun_vis > 0.04
		light.shadow_opacity = clampf(sun_vis * 1.05, 0.0, 0.88)
		light.shadow_blur = lerpf(1.45, 1.05, sun_vis)
		_apply_ao(light, sun_vis)
	else:
		_apply_ao(null, sun_vis)
	if _moon:
		_moon.rotation_degrees = Vector3(-52.0, factors.yaw + 180.0, 0.0)
		_moon.light_color = MOON_COLOR
		_moon.light_energy = MOON_ENERGY * night
		_moon.light_specular = 0.08
		_moon.shadow_enabled = false
	if env:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.background_color = _sky_color.sample(time_of_day)
		env.ambient_light_color = _ambient_color.sample(time_of_day)
		env.ambient_light_energy = _ambient_energy.sample(time_of_day).r
		env.fog_light_color = _fog_color.sample(time_of_day)
		env.fog_light_energy = lerpf(0.42, 1.02, clampf(factors.elev * 0.5 + 0.5, 0.0, 1.0))
		env.fog_sky_affect = 0.0
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = _exposure.sample(time_of_day).r
		env.adjustment_enabled = true
		env.adjustment_brightness = 1.0
		env.adjustment_contrast = _grade_contrast.sample(time_of_day).r
		env.adjustment_saturation = _grade_sat.sample(time_of_day).r
		_apply_sky(env, light, factors)


func _configure_sun(light: DirectionalLight3D) -> void:
	if light.has_meta("dn_configured"):
		return
	light.set_meta("dn_configured", true)
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = SUN_SHADOW_DISTANCE
	light.directional_shadow_pancake_size = 8.0
	light.shadow_bias = 0.045
	light.shadow_normal_bias = 1.1
	light.light_indirect_energy = 0.0
	light.light_volumetric_fog_energy = 0.0


func _apply_sky(env: Environment, light: DirectionalLight3D, factors: Dictionary) -> void:
	env.background_mode = Environment.BG_SKY
	if env.sky == null:
		env.sky = _SKY
	var mat := env.sky.sky_material as ShaderMaterial
	if mat == null:
		return
	var sky: Color = _sky_color.sample(time_of_day)
	var top := Color(sky.r * 0.56, sky.g * 0.70, minf(sky.b * 1.06, 1.0))
	var horizon := Color(
		minf(sky.r * 1.16 + 0.05, 1.0),
		minf(sky.g * 1.08 + 0.06, 1.0),
		minf(sky.b * 1.02 + 0.07, 1.0)
	)
	var ground := Color(sky.r * 0.88, sky.g * 0.90, sky.b * 0.92).lerp(horizon, 0.62)
	mat.set_shader_parameter("sky_top", top)
	mat.set_shader_parameter("sky_horizon", horizon)
	mat.set_shader_parameter("sky_ground", ground)
	var sun_dir := _forward_dir(light, Vector3(0.28, 0.82, 0.40))
	mat.set_shader_parameter("sun_dir", sun_dir)
	mat.set_shader_parameter("sun_color", _sun_color.sample(time_of_day))
	mat.set_shader_parameter("sun_energy", _energy.sample(time_of_day).r * float(factors.sun_vis))
	var moon_dir := _forward_dir(_moon, Vector3(-0.22, 0.72, -0.42))
	mat.set_shader_parameter("moon_dir", moon_dir)
	mat.set_shader_parameter("moon_energy", float(factors.night))
	mat.set_shader_parameter("cloud_time", world_time * DAY_LENGTH)
	mat.set_shader_parameter("cloud_amount", _cloud_amount_from_camera())
	_apply_cloud_layer()


func _sync_cloud_amount() -> void:
	var amount: float = _cloud_amount_from_camera()
	var env := _find_env()
	if env and env.sky:
		var mat := env.sky.sky_material as ShaderMaterial
		if mat:
			mat.set_shader_parameter("cloud_amount", amount)
	_apply_cloud_layer(amount)


func _apply_cloud_layer(amount: float = -1.0) -> void:
	var mat: ShaderMaterial = ProceduralTacticsArena.get_shared_cloud_layer_material()
	if mat == null:
		return
	if amount < 0.0:
		amount = _cloud_amount_from_camera()
	mat.set_shader_parameter("cloud_amount", amount)
	mat.set_shader_parameter("cloud_time", world_time * DAY_LENGTH)


func _forward_dir(node: Node3D, fallback: Vector3) -> Vector3:
	if node == null:
		return fallback.normalized()
	var dir: Vector3
	if node.is_inside_tree():
		dir = -node.global_transform.basis.z
	else:
		dir = -node.transform.basis.z
	if dir.length_squared() < 0.0001:
		return fallback.normalized()
	return dir.normalized()


func _cloud_amount_from_camera() -> float:
	var cam := _find_camera()
	if cam == null:
		return 0.0
	return smoothstep(26.0, 58.0, cam.fov)


func _find_camera() -> Camera3D:
	if not is_inside_tree():
		return null
	var viewport := get_viewport()
	if viewport:
		var current: Camera3D = viewport.get_camera_3d()
		if current:
			return current
	var node: Node = get_parent()
	while node:
		var cams: Array[Node] = node.find_children("*", "Camera3D", true, false)
		if not cams.is_empty():
			return cams[0] as Camera3D
		node = node.get_parent()
	return null


func _apply_ao(light: DirectionalLight3D, sun_vis: float) -> void:
	var mat: ShaderMaterial = _AO_OVERLAY.get_material()
	if mat == null:
		return
	var sun_dir := Vector3(0.3, 0.9, 0.2)
	if light:
		sun_dir = -light.global_transform.basis.z
	if sun_dir.length_squared() < 0.0001:
		sun_dir = Vector3(0.3, 0.9, 0.2)
	mat.set_shader_parameter("sun_dir_world", sun_dir.normalized())
	mat.set_shader_parameter("contact_intensity", 0.38 * sun_vis)
	mat.set_shader_parameter("ao_intensity", lerpf(0.56, 0.4, sun_vis))


func _apply_water(night: float) -> void:
	var mat: ShaderMaterial = ProceduralTacticsArena.get_shared_water_material()
	if mat:
		mat.set_shader_parameter("night_amount", night)


func _apply_landscape(factors: Dictionary) -> void:
	var mat: ShaderMaterial = DistantLandscape.get_shared_material()
	if mat == null:
		return
	var night: float = float(factors.night)
	var sun_vis: float = float(factors.sun_vis)
	mat.set_shader_parameter("night_amount", night)
	var sun: Color = _sun_color.sample(time_of_day)
	var amb: Color = _ambient_color.sample(time_of_day)
	var tint: Color = Color.WHITE.lerp(sun, sun_vis * 0.28)
	tint = tint.lerp(amb, night * 0.62)
	mat.set_shader_parameter("day_tint", Vector3(tint.r, tint.g, tint.b))


func _apply_tile_lights(amount: float) -> void:
	if not is_inside_tree():
		return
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
