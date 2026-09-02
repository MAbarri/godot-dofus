class_name LightingTuner
extends PanelContainer

var _env: Environment = null
var _quad_mat: StandardMaterial3D = null
var _bound_light: DirectionalLight3D = null
var _light_dirty: bool = false
var _syncing: bool = false

var _env_defaults: Dictionary = {}
var _quad_default: Color = Color.WHITE
var _light_defaults: Dictionary = {}

var _sun_energy: HSlider
var _sun_specular: HSlider
var _sun_pitch: HSlider
var _sun_yaw: HSlider
var _sun_color: ColorPickerButton
var _shadow_on: CheckButton
var _shadow_blur: HSlider
var _shadow_dist: HSlider
var _amb_source: OptionButton
var _amb_energy: HSlider
var _amb_color: ColorPickerButton
var _fog_on: CheckButton
var _fog_density: HSlider
var _fog_energy: HSlider
var _fog_height: HSlider
var _fog_height_density: HSlider
var _fog_color: ColorPickerButton
var _glow_on: CheckButton
var _glow_intensity: HSlider
var _glow_bloom: HSlider
var _glow_hdr: HSlider
var _glow_blend: OptionButton
var _tone_mode: OptionButton
var _tone_exposure: HSlider
var _tone_white: HSlider
var _adj_on: CheckButton
var _adj_bright: HSlider
var _adj_contrast: HSlider
var _adj_sat: HSlider
var _bg_color: ColorPickerButton
var _quad_color: ColorPickerButton
var _outline_on: CheckButton
var _outline_width: HSlider
var _outline_color: ColorPickerButton
var _water_shallow: ColorPickerButton
var _water_deep: ColorPickerButton
var _water_speed: HSlider
var _water_scale: HSlider
var _haze_color: ColorPickerButton
var _haze_opacity: HSlider
var _land_enabled: CheckButton
var _land_neighbors: CheckButton
var _land_extent: HSlider
var _land_surface: HSlider
var _land_hole: HSlider
var _land_skirt_end: HSlider
var _land_hills_start: HSlider
var _land_hills_end: HSlider
var _land_peaks_start: HSlider
var _land_peaks_end: HSlider
var _land_skirt_h: HSlider
var _land_hills_h: HSlider
var _land_peaks_h: HSlider
var _land_grass: ColorPickerButton
var _land_grass_tip: ColorPickerButton
var _land_rock: ColorPickerButton
var _land_snow: ColorPickerButton
var _land_placeholder: ColorPickerButton
var _cam_fov: HSlider
var _cam_combat: HSlider
var _cam_explore: HSlider
var _cam_landscape: HSlider
var _status: Label

const _OUTLINE_DEFAULT_WIDTH: float = 0.01;
const _OUTLINE_DEFAULT_COLOR: Color = Color(0.0, 0.0, 0.0, 1.0)
const _WATER_DEFAULT_SHALLOW: Color = Color(0.2285, 0.763, 0.8473, 1.0)
const _WATER_DEFAULT_DEEP: Color = Color(0.1383, 0.553, 0.7101, 1.0)
const _WATER_DEFAULT_SPEED: float = 0.72
const _WATER_DEFAULT_SCALE: float = 0.10
const _HAZE_DEFAULT_COLOR: Color = Color(0.0843, 0.286, 0.4102, 0.0)
const _CAM_DEFAULT_COMBAT: float = 1.2
const _CAM_DEFAULT_EXPLORE: float = 1.7
const _CAM_DEFAULT_LANDSCAPE: float = 0.5

var _cam_defaults: Dictionary = {}


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 40
	clip_contents = true
	_resolve_targets()
	_snapshot_defaults()
	_build()
	set_process(false)


func _process(_delta: float) -> void:
	var light: DirectionalLight3D = _find_light()
	if light == _bound_light:
		return
	_bound_light = light
	if light == null:
		return
	if _light_defaults.is_empty():
		_snapshot_light(light)
	if _light_dirty:
		_apply_light()
	else:
		_pull_light_into_controls(light)


func toggle() -> void:
	visible = not visible
	set_process(visible)
	if visible:
		_resolve_targets()
		_sync_camera_controls()
		_sync_landscape_controls()


func _main() -> Node:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	return tree.root.get_child(0)


func _resolve_targets() -> void:
	var main: Node = _main()
	if main == null:
		return
	var we: WorldEnvironment = main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we:
		_env = we.environment
	var quad: MeshInstance3D = main.get_node_or_null("BackgroundQuad") as MeshInstance3D
	if quad:
		_quad_mat = quad.get_surface_override_material(0) as StandardMaterial3D


func _find_light() -> DirectionalLight3D:
	var main: Node = _main()
	if main == null:
		return null
	var world: Node = main.get_node_or_null("World")
	if world == null:
		return null
	var lights: Array[Node] = world.find_children("*", "DirectionalLight3D", true, false)
	if lights.is_empty():
		return null
	return lights[0] as DirectionalLight3D


func _snapshot_defaults() -> void:
	if _env:
		_env_defaults = {
			"background_color": _env.background_color,
			"ambient_light_source": _env.ambient_light_source,
			"ambient_light_color": _env.ambient_light_color,
			"ambient_light_energy": _env.ambient_light_energy,
			"fog_enabled": _env.fog_enabled,
			"fog_light_color": _env.fog_light_color,
			"fog_light_energy": _env.fog_light_energy,
			"fog_density": _env.fog_density,
			"fog_height": _env.fog_height,
			"fog_height_density": _env.fog_height_density,
			"glow_enabled": _env.glow_enabled,
			"glow_intensity": _env.glow_intensity,
			"glow_bloom": _env.glow_bloom,
			"glow_hdr_threshold": _env.glow_hdr_threshold,
			"glow_blend_mode": _env.glow_blend_mode,
			"tonemap_mode": _env.tonemap_mode,
			"tonemap_exposure": _env.tonemap_exposure,
			"tonemap_white": _env.tonemap_white,
			"adjustment_enabled": _env.adjustment_enabled,
			"adjustment_brightness": _env.adjustment_brightness,
			"adjustment_contrast": _env.adjustment_contrast,
			"adjustment_saturation": _env.adjustment_saturation,
		}
	if _quad_mat:
		_quad_default = _quad_mat.albedo_color


func _snapshot_light(light: DirectionalLight3D) -> void:
	_light_defaults = {
		"light_energy": light.light_energy,
		"light_color": light.light_color,
		"light_specular": light.light_specular,
		"shadow_enabled": light.shadow_enabled,
		"shadow_blur": light.shadow_blur,
		"directional_shadow_max_distance": light.directional_shadow_max_distance,
		"rotation_degrees": light.rotation_degrees,
		"position": light.position,
	}


func _build() -> void:
	var pad: MarginContainer = MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	add_child(pad)
	var outer: VBoxContainer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	pad.add_child(outer)
	_build_header(outer)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var col: VBoxContainer = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	scroll.add_child(col)
	_build_landscape(col)
	_build_haze(col)
	_build_sun(col)
	_build_camera(col)
	_build_outline(col)
	_build_water(col)
	_build_ambient(col)
	_build_fog(col)
	_build_glow(col)
	_build_tonemap(col)
	_build_grade(col)
	_build_backdrop(col)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 11)
	_status.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	outer.add_child(_status)


func _build_header(outer: VBoxContainer) -> void:
	var header: HBoxContainer = HBoxContainer.new()
	outer.add_child(header)
	var title: Label = Label.new()
	title.text = "Lighting / Landscape"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	header.add_child(title)
	var dump_btn: Button = Button.new()
	dump_btn.text = "Copy"
	dump_btn.pressed.connect(_dump)
	header.add_child(dump_btn)
	var reset_btn: Button = Button.new()
	reset_btn.text = "Reset"
	reset_btn.pressed.connect(_reset)
	header.add_child(reset_btn)
	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(32, 32)
	close_btn.pressed.connect(func() -> void: visible = false)
	header.add_child(close_btn)


func _section(parent: VBoxContainer, title: String) -> void:
	var lbl: Label = Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	parent.add_child(lbl)


func _slider(parent: Control, title: String, vmin: float, vmax: float, step: float, value: float, on_change: Callable) -> HSlider:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var lab: Label = Label.new()
	lab.text = title
	lab.custom_minimum_size = Vector2(108, 0)
	lab.add_theme_font_size_override("font_size", 12)
	row.add_child(lab)
	var sl: HSlider = HSlider.new()
	sl.min_value = vmin
	sl.max_value = vmax
	sl.step = step
	sl.value = value
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(80, 0)
	row.add_child(sl)
	var val: Label = Label.new()
	val.custom_minimum_size = Vector2(44, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_font_size_override("font_size", 11)
	val.text = "%.2f" % value
	row.add_child(val)
	sl.value_changed.connect(func(v: float) -> void:
		val.text = "%.2f" % v
		on_change.call(v)
	)
	return sl


func _toggle(parent: Control, title: String, on: bool, on_change: Callable) -> CheckButton:
	var btn: CheckButton = CheckButton.new()
	btn.text = title
	btn.button_pressed = on
	btn.toggled.connect(on_change)
	parent.add_child(btn)
	return btn


func _color(parent: Control, title: String, color: Color, on_change: Callable, with_alpha: bool = false) -> ColorPickerButton:
	var row: HBoxContainer = HBoxContainer.new()
	parent.add_child(row)
	var lab: Label = Label.new()
	lab.text = title
	lab.custom_minimum_size = Vector2(108, 0)
	lab.add_theme_font_size_override("font_size", 12)
	row.add_child(lab)
	var btn: ColorPickerButton = ColorPickerButton.new()
	btn.custom_minimum_size = Vector2(72, 24)
	btn.color = color
	btn.get_picker().edit_alpha = with_alpha
	btn.color_changed.connect(on_change)
	row.add_child(btn)
	return btn


func _options(parent: Control, title: String, items: PackedStringArray, selected: int, on_change: Callable) -> OptionButton:
	var row: HBoxContainer = HBoxContainer.new()
	parent.add_child(row)
	var lab: Label = Label.new()
	lab.text = title
	lab.custom_minimum_size = Vector2(108, 0)
	lab.add_theme_font_size_override("font_size", 12)
	row.add_child(lab)
	var opt: OptionButton = OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item: String in items:
		opt.add_item(item)
	opt.selected = clampi(selected, 0, items.size() - 1)
	opt.item_selected.connect(on_change)
	row.add_child(opt)
	return opt


func _build_sun(col: VBoxContainer) -> void:
	_section(col, "Sun")
	var e: float = 1.0
	var spec: float = 0.5
	var pitch: float = -45.0
	var yaw: float = 45.0
	var colr: Color = Color.WHITE
	var sh_on: bool = true
	var blur: float = 0.5
	var dist: float = 30.0
	var light: DirectionalLight3D = _find_light()
	if light:
		e = light.light_energy
		spec = light.light_specular
		pitch = light.rotation_degrees.x
		yaw = light.rotation_degrees.y
		colr = light.light_color
		sh_on = light.shadow_enabled
		blur = light.shadow_blur
		dist = light.directional_shadow_max_distance
	_sun_energy = _slider(col, "Energy", 0.0, 4.0, 0.05, e, func(v: float) -> void: _touch_light(); if _bound_light: _bound_light.light_energy = v)
	_sun_specular = _slider(col, "Specular", 0.0, 2.0, 0.05, spec, func(v: float) -> void: _touch_light(); if _bound_light: _bound_light.light_specular = v)
	_sun_pitch = _slider(col, "Pitch", -90.0, 90.0, 1.0, pitch, func(_v: float) -> void: _touch_light(); _apply_sun_rotation())
	_sun_yaw = _slider(col, "Yaw", -180.0, 180.0, 1.0, yaw, func(_v: float) -> void: _touch_light(); _apply_sun_rotation())
	_sun_color = _color(col, "Color", colr, func(c: Color) -> void: _touch_light(); if _bound_light: _bound_light.light_color = c)
	_shadow_on = _toggle(col, "Shadows", sh_on, func(on: bool) -> void: _touch_light(); if _bound_light: _bound_light.shadow_enabled = on)
	_shadow_blur = _slider(col, "Shadow blur", 0.0, 4.0, 0.05, blur, func(v: float) -> void: _touch_light(); if _bound_light: _bound_light.shadow_blur = v)
	_shadow_dist = _slider(col, "Shadow dist", 5.0, 80.0, 1.0, dist, func(v: float) -> void: _touch_light(); if _bound_light: _bound_light.directional_shadow_max_distance = v)


func _build_outline(col: VBoxContainer) -> void:
	_section(col, "3D outline")
	var mat: ShaderMaterial = ProceduralTacticsArena.get_shared_outline_material()
	var on: bool = float(mat.get_shader_parameter("outline_enabled")) >= 0.5
	var width: float = float(mat.get_shader_parameter("outline_width"))
	var colr: Color = mat.get_shader_parameter("outline_color") as Color
	_outline_on = _toggle(col, "Enabled", on, func(_v: bool) -> void: _apply_outline_settings())
	_outline_width = _slider(col, "Width", 0.0, 0.15, 0.001, width, func(_v: float) -> void: _apply_outline_settings())
	_outline_color = _color(col, "Color", colr, func(_c: Color) -> void: _apply_outline_settings(), true)


func _build_water(col: VBoxContainer) -> void:
	_section(col, "Water")
	var mat: ShaderMaterial = ProceduralTacticsArena.get_shared_water_material()
	var shallow: Color = mat.get_shader_parameter("shallow_color") as Color
	var deep: Color = mat.get_shader_parameter("deep_color") as Color
	var speed: float = float(mat.get_shader_parameter("wave_speed"))
	var scale: float = float(mat.get_shader_parameter("wave_scale"))
	_water_shallow = _color(col, "Shallow", shallow, func(_c: Color) -> void: _apply_water_settings(), true)
	_water_deep = _color(col, "Deep", deep, func(_c: Color) -> void: _apply_water_settings(), true)
	_water_speed = _slider(col, "Wave speed", 0.0, 2.0, 0.01, speed, func(_v: float) -> void: _apply_water_settings())
	_water_scale = _slider(col, "Wave scale", 0.1, 8.0, 0.05, scale, func(_v: float) -> void: _apply_water_settings())


func _build_haze(col: VBoxContainer) -> void:
	_section(col, "Beyond-map fog")
	var mat: StandardMaterial3D = ProceduralTacticsArena.get_shared_neighbor_haze_material()
	var tint: Color = mat.albedo_color
	_haze_color = _color(col, "Color", Color(tint.r, tint.g, tint.b, 1.0), func(_c: Color) -> void: _apply_haze_settings())
	_haze_opacity = _slider(col, "Opacity", 0.0, 1.0, 0.01, tint.a, func(_v: float) -> void: _apply_haze_settings())
	var hint: Label = Label.new()
	hint.text = "Frosts neighboring maps and the distant landscape. Copy dumps HAZE tint."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.75, 0.78, 0.82))
	col.add_child(hint)


func _find_arena() -> ProceduralTacticsArena:
	var main: Node = _main()
	if main == null:
		return null
	var world: Node = main.get_node_or_null("World")
	if world:
		var arenas: Array[Node] = world.find_children("*", "ProceduralTacticsArena", true, false)
		if not arenas.is_empty():
			return arenas[0] as ProceduralTacticsArena
	return get_tree().root.find_child("TacticsArena", true, false) as ProceduralTacticsArena


func _build_landscape(col: VBoxContainer) -> void:
	_section(col, "Distant landscape (live)")
	var arena: ProceduralTacticsArena = _find_arena()
	var enabled: bool = true if arena == null else arena.distant_landscape_enabled
	var neighbors: bool = true if arena == null else arena.distant_landscape_include_neighbors
	var extent: float = 150.0 if arena == null else arena.distant_landscape_extent
	var surface: float = 0.1 if arena == null else arena.distant_landscape_surface_height
	var hole: float = -0.3 if arena == null else arena.distant_landscape_hole_margin
	var skirt_end: float = 7.5 if arena == null else arena.distant_landscape_skirt_end
	var hills_start: float = 1.0 if arena == null else arena.distant_landscape_hills_start
	var hills_end: float = 28.0 if arena == null else arena.distant_landscape_hills_end
	var peaks_start: float = 44.0 if arena == null else arena.distant_landscape_peaks_start
	var peaks_end: float = 134.5 if arena == null else arena.distant_landscape_peaks_end
	var skirt_h: float = 2.2 if arena == null else arena.distant_landscape_skirt_height
	var hills_h: float = 7.5 if arena == null else arena.distant_landscape_hills_height
	var peaks_h: float = 36.0 if arena == null else arena.distant_landscape_peaks_height
	_land_enabled = _toggle(col, "Enabled", enabled, func(_v: bool) -> void: _apply_landscape_settings())
	_land_neighbors = _toggle(col, "Include neighbors", neighbors, func(_v: bool) -> void: _apply_landscape_settings())
	_land_extent = _slider(col, "Size m (half-extent)", 0.0, 400.0, 1.0, extent, func(_v: float) -> void: _apply_landscape_settings())
	_land_surface = _slider(col, "Surface height m", 0.0, 8.0, 0.1, surface, func(_v: float) -> void: _apply_landscape_settings())
	_land_hole = _slider(col, "Hole margin", -2.0, 24.0, 0.1, hole, func(_v: float) -> void: _apply_landscape_settings())
	_land_skirt_end = _slider(col, "Skirt end m", 1.0, 40.0, 0.5, skirt_end, func(_v: float) -> void: _apply_landscape_settings())
	_land_hills_start = _slider(col, "Hills start m", 0.0, 60.0, 0.5, hills_start, func(_v: float) -> void: _apply_landscape_settings())
	_land_hills_end = _slider(col, "Hills end m", 5.0, 100.0, 0.5, hills_end, func(_v: float) -> void: _apply_landscape_settings())
	_land_peaks_start = _slider(col, "Peaks start m", 5.0, 120.0, 0.5, peaks_start, func(_v: float) -> void: _apply_landscape_settings())
	_land_peaks_end = _slider(col, "Peaks end m", 10.0, 160.0, 0.5, peaks_end, func(_v: float) -> void: _apply_landscape_settings())
	_land_skirt_h = _slider(col, "Skirt height", 0.0, 6.0, 0.05, skirt_h, func(_v: float) -> void: _apply_landscape_settings())
	_land_hills_h = _slider(col, "Hills height", 0.0, 24.0, 0.1, hills_h, func(_v: float) -> void: _apply_landscape_settings())
	_land_peaks_h = _slider(col, "Peaks height", 0.0, 80.0, 0.1, peaks_h, func(_v: float) -> void: _apply_landscape_settings())
	var grass: Color = Color(0.2392, 0.4059, 0.5529) if arena == null else arena.distant_landscape_grass_color
	var grass_tip: Color = Color(0.0681, 0.4578, 0.4968) if arena == null else arena.distant_landscape_grass_tip_color
	var rock: Color = Color(0.46, 0.40, 0.34) if arena == null else arena.distant_landscape_rock_color
	var snow: Color = Color(0.84, 0.87, 0.90) if arena == null else arena.distant_landscape_snow_color
	_section(col, "Landscape colors")
	_land_grass = _color(col, "Grass", grass, func(_c: Color) -> void: _apply_landscape_settings())
	_land_grass_tip = _color(col, "Grass tip", grass_tip, func(_c: Color) -> void: _apply_landscape_settings())
	_land_rock = _color(col, "Rock", rock, func(_c: Color) -> void: _apply_landscape_settings())
	_land_snow = _color(col, "Snow", snow, func(_c: Color) -> void: _apply_landscape_settings())
	var placeholder: Color = Color(0.0965, 0.2109, 0.0531) if arena == null else arena.map_placeholder_color
	_land_placeholder = _color(col, "Far map fill", placeholder, func(_c: Color) -> void: _apply_placeholder_color())
	var hint: Label = Label.new()
	hint.text = "Grass = low apron. Rock = slopes. Snow = high peaks. Tip tints the low grass. Far map fill is the green plane shown when a distant map is culled."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.75, 0.78, 0.82))
	col.add_child(hint)


func _apply_landscape_settings() -> void:
	if _syncing or _land_enabled == null or _land_snow == null:
		return
	var arena: ProceduralTacticsArena = _find_arena()
	if arena == null:
		_status.text = "No arena loaded — enter a map first"
		return
	arena.apply_distant_landscape_settings({
		"enabled": _land_enabled.button_pressed,
		"include_neighbors": _land_neighbors.button_pressed,
		"extent": _land_extent.value,
		"surface_height": _land_surface.value,
		"hole_margin": _land_hole.value,
		"skirt_end": _land_skirt_end.value,
		"hills_start": _land_hills_start.value,
		"hills_end": _land_hills_end.value,
		"peaks_start": _land_peaks_start.value,
		"peaks_end": _land_peaks_end.value,
		"skirt_height": _land_skirt_h.value,
		"hills_height": _land_hills_h.value,
		"peaks_height": _land_peaks_h.value,
		"grass_color": _land_grass.color,
		"grass_tip_color": _land_grass_tip.color,
		"rock_color": _land_rock.color,
		"snow_color": _land_snow.color,
	})
	_status.text = "Landscape rebuilt"


func _sync_landscape_controls() -> void:
	if _land_enabled == null or _land_placeholder == null:
		return
	var arena: ProceduralTacticsArena = _find_arena()
	if arena == null:
		return
	_syncing = true
	_land_enabled.button_pressed = arena.distant_landscape_enabled
	_land_neighbors.button_pressed = arena.distant_landscape_include_neighbors
	_land_extent.value = arena.distant_landscape_extent
	_land_surface.value = arena.distant_landscape_surface_height
	_land_hole.value = arena.distant_landscape_hole_margin
	_land_skirt_end.value = arena.distant_landscape_skirt_end
	_land_hills_start.value = arena.distant_landscape_hills_start
	_land_hills_end.value = arena.distant_landscape_hills_end
	_land_peaks_start.value = arena.distant_landscape_peaks_start
	_land_peaks_end.value = arena.distant_landscape_peaks_end
	_land_skirt_h.value = arena.distant_landscape_skirt_height
	_land_hills_h.value = arena.distant_landscape_hills_height
	_land_peaks_h.value = arena.distant_landscape_peaks_height
	_land_grass.color = arena.distant_landscape_grass_color
	_land_grass_tip.color = arena.distant_landscape_grass_tip_color
	_land_rock.color = arena.distant_landscape_rock_color
	_land_snow.color = arena.distant_landscape_snow_color
	_land_placeholder.color = arena.map_placeholder_color
	_syncing = false


func _apply_placeholder_color() -> void:
	if _syncing or _land_placeholder == null:
		return
	var arena: ProceduralTacticsArena = _find_arena()
	if arena == null:
		return
	arena.map_placeholder_color = _land_placeholder.color


func _apply_outline_settings() -> void:
	if _syncing or _outline_on == null:
		return
	var mat: ShaderMaterial = ProceduralTacticsArena.get_shared_outline_material()
	mat.set_shader_parameter("outline_enabled", 1.0 if _outline_on.button_pressed else 0.0)
	mat.set_shader_parameter("outline_width", _outline_width.value)
	mat.set_shader_parameter("outline_color", _outline_color.color)


func _apply_water_settings() -> void:
	if _syncing or _water_shallow == null:
		return
	var mat: ShaderMaterial = ProceduralTacticsArena.get_shared_water_material()
	mat.set_shader_parameter("shallow_color", _water_shallow.color)
	mat.set_shader_parameter("deep_color", _water_deep.color)
	mat.set_shader_parameter("wave_speed", _water_speed.value)
	mat.set_shader_parameter("wave_scale", _water_scale.value)


func _apply_haze_settings() -> void:
	if _syncing or _haze_color == null or _haze_opacity == null:
		return
	var c: Color = _haze_color.color
	var haze: Color = Color(c.r, c.g, c.b, _haze_opacity.value)
	ProceduralTacticsArena.get_shared_neighbor_haze_material().albedo_color = haze
	ProceduralTacticsArena.get_shared_water_material().set_shader_parameter("haze_color", haze)


func _t_cam() -> TacticsCamera:
	var main: Node = _main()
	if main == null:
		return null
	return main.get_node_or_null("Camera/TacticsCamera") as TacticsCamera


func _snapshot_camera(cam: TacticsCamera) -> void:
	if not _cam_defaults.is_empty() or cam == null or cam.res == null:
		return
	_cam_defaults = {
		"base_fov": cam.res.base_fov,
		"combat_zoom_factor": cam.res.combat_zoom_factor,
		"exploration_zoom_factor": cam.res.exploration_zoom_factor,
		"landscape_zoom_factor": cam.res.landscape_zoom_factor,
	}


func _build_camera(col: VBoxContainer) -> void:
	_section(col, "Camera")
	var fov: float = 51.0
	var combat: float = _CAM_DEFAULT_COMBAT
	var explore: float = _CAM_DEFAULT_EXPLORE
	var landscape: float = _CAM_DEFAULT_LANDSCAPE
	var cam: TacticsCamera = _t_cam()
	if cam and cam.res:
		_snapshot_camera(cam)
		fov = cam.res.current_fov if cam.res.current_fov > 0.0 else cam.cam_node.fov
		combat = cam.res.combat_zoom_factor
		explore = cam.res.exploration_zoom_factor
		landscape = cam.res.landscape_zoom_factor
	_cam_fov = _slider(col, "FOV", 18.0, 97.0, 0.5, fov, func(v: float) -> void: _apply_camera_fov(v))
	_cam_combat = _slider(col, "Combat FOV ×", 1.0, 2.5, 0.05, combat, func(_v: float) -> void: _apply_camera_factors())
	_cam_explore = _slider(col, "Explore FOV ×", 1.0, 2.5, 0.05, explore, func(_v: float) -> void: _apply_camera_factors())
	_cam_landscape = _slider(col, "Landscape FOV ×", 0.3, 1.0, 0.05, landscape, func(_v: float) -> void: _apply_camera_factors())


func _apply_camera_fov(v: float) -> void:
	if _syncing:
		return
	var cam: TacticsCamera = _t_cam()
	if cam == null or cam.res == null:
		return
	cam.res.target_fov = v
	cam.res.current_fov = v
	cam.cam_node.fov = v


func _apply_camera_factors() -> void:
	if _syncing or _cam_combat == null:
		return
	var cam: TacticsCamera = _t_cam()
	if cam == null or cam.res == null:
		return
	cam.res.combat_zoom_factor = _cam_combat.value
	cam.res.exploration_zoom_factor = _cam_explore.value
	cam.res.landscape_zoom_factor = _cam_landscape.value
	var fov: float = cam.res.get_baseline_fov()
	cam.res.target_fov = fov
	cam.res.current_fov = fov
	cam.cam_node.fov = fov
	_syncing = true
	_cam_fov.value = fov
	_syncing = false


func _sync_camera_controls() -> void:
	if _cam_fov == null:
		return
	var cam: TacticsCamera = _t_cam()
	if cam == null or cam.res == null:
		return
	_snapshot_camera(cam)
	var was_syncing: bool = _syncing
	_syncing = true
	_cam_fov.value = cam.res.current_fov if cam.res.current_fov > 0.0 else cam.cam_node.fov
	_cam_combat.value = cam.res.combat_zoom_factor
	_cam_explore.value = cam.res.exploration_zoom_factor
	_cam_landscape.value = cam.res.landscape_zoom_factor
	_syncing = was_syncing


func _build_ambient(col: VBoxContainer) -> void:
	_section(col, "Ambient")
	var src: int = 0
	var energy: float = 1.0
	var colr: Color = Color(0.3, 0.3, 0.3)
	if _env:
		src = _env.ambient_light_source
		energy = _env.ambient_light_energy
		colr = _env.ambient_light_color
	_amb_source = _options(col, "Source", PackedStringArray(["Disabled", "Color", "Sky"]), src, func(i: int) -> void:
		if _env:
			_env.ambient_light_source = i as Environment.AmbientSource
	)
	_amb_energy = _slider(col, "Energy", 0.0, 4.0, 0.05, energy, func(v: float) -> void: if _env: _env.ambient_light_energy = v)
	_amb_color = _color(col, "Color", colr, func(c: Color) -> void: if _env: _env.ambient_light_color = c)


func _build_fog(col: VBoxContainer) -> void:
	_section(col, "Fog")
	var on: bool = true
	var density: float = 0.008
	var energy: float = 1.0
	var height: float = 0.0
	var hden: float = 0.0
	var colr: Color = Color(0.55, 0.6, 0.65)
	if _env:
		on = _env.fog_enabled
		density = _env.fog_density
		energy = _env.fog_light_energy
		height = _env.fog_height
		hden = _env.fog_height_density
		colr = _env.fog_light_color
	_fog_on = _toggle(col, "Enabled", on, func(v: bool) -> void: if _env: _env.fog_enabled = v)
	_fog_density = _slider(col, "Density", 0.0, 0.08, 0.001, density, func(v: float) -> void: if _env: _env.fog_density = v)
	_fog_energy = _slider(col, "Energy", 0.0, 4.0, 0.05, energy, func(v: float) -> void: if _env: _env.fog_light_energy = v)
	_fog_height = _slider(col, "Height", -10.0, 20.0, 0.1, height, func(v: float) -> void: if _env: _env.fog_height = v)
	_fog_height_density = _slider(col, "Height dens", 0.0, 2.0, 0.01, hden, func(v: float) -> void: if _env: _env.fog_height_density = v)
	_fog_color = _color(col, "Color", colr, func(c: Color) -> void: if _env: _env.fog_light_color = c)


func _build_glow(col: VBoxContainer) -> void:
	_section(col, "Glow")
	var on: bool = true
	var intensity: float = 0.6
	var bloom: float = 0.1
	var hdr: float = 1.0
	var blend: int = 2
	if _env:
		on = _env.glow_enabled
		intensity = _env.glow_intensity
		bloom = _env.glow_bloom
		hdr = _env.glow_hdr_threshold
		blend = _env.glow_blend_mode
	_glow_on = _toggle(col, "Enabled", on, func(v: bool) -> void: if _env: _env.glow_enabled = v)
	_glow_intensity = _slider(col, "Intensity", 0.0, 4.0, 0.05, intensity, func(v: float) -> void: if _env: _env.glow_intensity = v)
	_glow_bloom = _slider(col, "Bloom", 0.0, 2.0, 0.01, bloom, func(v: float) -> void: if _env: _env.glow_bloom = v)
	_glow_hdr = _slider(col, "HDR thresh", 0.0, 4.0, 0.05, hdr, func(v: float) -> void: if _env: _env.glow_hdr_threshold = v)
	_glow_blend = _options(col, "Blend", PackedStringArray(["Additive", "Screen", "Softlight", "Replace", "Mix"]), blend, func(i: int) -> void:
		if _env:
			_env.glow_blend_mode = i as Environment.GlowBlendMode
	)


func _build_tonemap(col: VBoxContainer) -> void:
	_section(col, "Tonemap")
	var mode: int = 0
	var exposure: float = 1.0
	var white: float = 1.0
	if _env:
		mode = _env.tonemap_mode
		exposure = _env.tonemap_exposure
		white = _env.tonemap_white
	_tone_mode = _options(col, "Mode", PackedStringArray(["Linear", "Reinhard", "Filmic", "ACES"]), mode, func(i: int) -> void:
		if _env:
			_env.tonemap_mode = i as Environment.ToneMapper
	)
	_tone_exposure = _slider(col, "Exposure", 0.1, 4.0, 0.05, exposure, func(v: float) -> void: if _env: _env.tonemap_exposure = v)
	_tone_white = _slider(col, "White", 0.1, 8.0, 0.05, white, func(v: float) -> void: if _env: _env.tonemap_white = v)


func _build_grade(col: VBoxContainer) -> void:
	_section(col, "Color grade")
	var on: bool = true
	var bright: float = 1.0
	var contrast: float = 1.05
	var sat: float = 1.1
	if _env:
		on = _env.adjustment_enabled
		bright = _env.adjustment_brightness
		contrast = _env.adjustment_contrast
		sat = _env.adjustment_saturation
	_adj_on = _toggle(col, "Enabled", on, func(v: bool) -> void: if _env: _env.adjustment_enabled = v)
	_adj_bright = _slider(col, "Brightness", 0.2, 2.5, 0.01, bright, func(v: float) -> void: if _env: _env.adjustment_brightness = v)
	_adj_contrast = _slider(col, "Contrast", 0.2, 2.5, 0.01, contrast, func(v: float) -> void: if _env: _env.adjustment_contrast = v)
	_adj_sat = _slider(col, "Saturation", 0.0, 2.5, 0.01, sat, func(v: float) -> void: if _env: _env.adjustment_saturation = v)


func _build_backdrop(col: VBoxContainer) -> void:
	_section(col, "Backdrop")
	var bg: Color = Color(0.76, 0.80, 0.86)
	var quad: Color = Color(0.5, 0.45, 0.38)
	if _env:
		bg = _env.background_color
	if _quad_mat:
		quad = _quad_mat.albedo_color
	_bg_color = _color(col, "Clear color", bg, func(c: Color) -> void: if _env: _env.background_color = c)
	_quad_color = _color(col, "Parchment", quad, func(c: Color) -> void: if _quad_mat: _quad_mat.albedo_color = c)


func _touch_light() -> void:
	if _syncing:
		return
	_light_dirty = true
	if _bound_light == null:
		_bound_light = _find_light()


func _apply_sun_rotation() -> void:
	if _bound_light == null or _sun_pitch == null or _sun_yaw == null:
		return
	_bound_light.rotation_degrees = Vector3(_sun_pitch.value, _sun_yaw.value, 0.0)


func _apply_light() -> void:
	if _bound_light == null:
		return
	_bound_light.light_energy = _sun_energy.value
	_bound_light.light_specular = _sun_specular.value
	_bound_light.light_color = _sun_color.color
	_bound_light.shadow_enabled = _shadow_on.button_pressed
	_bound_light.shadow_blur = _shadow_blur.value
	_bound_light.directional_shadow_max_distance = _shadow_dist.value
	_apply_sun_rotation()


func _pull_light_into_controls(light: DirectionalLight3D) -> void:
	if _sun_energy == null:
		return
	_syncing = true
	_sun_energy.value = light.light_energy
	_sun_specular.value = light.light_specular
	_sun_pitch.value = light.rotation_degrees.x
	_sun_yaw.value = light.rotation_degrees.y
	_sun_color.color = light.light_color
	_shadow_on.button_pressed = light.shadow_enabled
	_shadow_blur.value = light.shadow_blur
	_shadow_dist.value = light.directional_shadow_max_distance
	_syncing = false


func _reset() -> void:
	_light_dirty = false
	if _env:
		for key: String in _env_defaults.keys():
			_env.set(key, _env_defaults[key])
	if _quad_mat:
		_quad_mat.albedo_color = _quad_default
	var light: DirectionalLight3D = _find_light()
	_bound_light = light
	if light and not _light_defaults.is_empty():
		light.light_energy = float(_light_defaults["light_energy"])
		light.light_color = _light_defaults["light_color"]
		light.light_specular = float(_light_defaults["light_specular"])
		light.shadow_enabled = bool(_light_defaults["shadow_enabled"])
		light.shadow_blur = float(_light_defaults["shadow_blur"])
		light.directional_shadow_max_distance = float(_light_defaults["directional_shadow_max_distance"])
		light.rotation_degrees = _light_defaults["rotation_degrees"]
		light.position = _light_defaults["position"]
	_reset_style_materials()
	_reset_camera()
	_reset_landscape()
	_sync_controls_from_scene()
	_sync_landscape_controls()
	_status.text = "Reset to scene defaults"


func _reset_landscape() -> void:
	var arena: ProceduralTacticsArena = _find_arena()
	if arena == null:
		return
	arena.apply_distant_landscape_settings({
		"enabled": true,
		"include_neighbors": true,
		"extent": 150.0,
		"surface_height": 0.1,
		"hole_margin": -0.3,
		"skirt_end": 7.5,
		"hills_start": 1.0,
		"hills_end": 28.0,
		"peaks_start": 44.0,
		"peaks_end": 134.5,
		"skirt_height": 2.2,
		"hills_height": 7.5,
		"peaks_height": 36.0,
		"grass_color": Color(0.2392, 0.4059, 0.5529),
		"grass_tip_color": Color(0.0681, 0.4578, 0.4968),
		"rock_color": Color(0.46, 0.40, 0.34),
		"snow_color": Color(0.84, 0.87, 0.90),
	})
	arena.map_placeholder_color = Color(0.0965, 0.2109, 0.0531)


func _sync_controls_from_scene() -> void:
	if _env == null:
		return
	_syncing = true
	_amb_source.selected = _env.ambient_light_source
	_amb_energy.value = _env.ambient_light_energy
	_amb_color.color = _env.ambient_light_color
	_fog_on.button_pressed = _env.fog_enabled
	_fog_density.value = _env.fog_density
	_fog_energy.value = _env.fog_light_energy
	_fog_height.value = _env.fog_height
	_fog_height_density.value = _env.fog_height_density
	_fog_color.color = _env.fog_light_color
	_glow_on.button_pressed = _env.glow_enabled
	_glow_intensity.value = _env.glow_intensity
	_glow_bloom.value = _env.glow_bloom
	_glow_hdr.value = _env.glow_hdr_threshold
	_glow_blend.selected = _env.glow_blend_mode
	_tone_mode.selected = _env.tonemap_mode
	_tone_exposure.value = _env.tonemap_exposure
	_tone_white.value = _env.tonemap_white
	_adj_on.button_pressed = _env.adjustment_enabled
	_adj_bright.value = _env.adjustment_brightness
	_adj_contrast.value = _env.adjustment_contrast
	_adj_sat.value = _env.adjustment_saturation
	_bg_color.color = _env.background_color
	if _quad_mat:
		_quad_color.color = _quad_mat.albedo_color
	_sync_style_controls()
	_sync_camera_controls()
	if _bound_light:
		_pull_light_into_controls(_bound_light)
	_syncing = false


func _sync_style_controls() -> void:
	if _outline_on == null:
		return
	var outline: ShaderMaterial = ProceduralTacticsArena.get_shared_outline_material()
	_outline_on.button_pressed = float(outline.get_shader_parameter("outline_enabled")) >= 0.5
	_outline_width.value = float(outline.get_shader_parameter("outline_width"))
	_outline_color.color = outline.get_shader_parameter("outline_color") as Color
	var water: ShaderMaterial = ProceduralTacticsArena.get_shared_water_material()
	_water_shallow.color = water.get_shader_parameter("shallow_color") as Color
	_water_deep.color = water.get_shader_parameter("deep_color") as Color
	_water_speed.value = float(water.get_shader_parameter("wave_speed"))
	_water_scale.value = float(water.get_shader_parameter("wave_scale"))
	var haze: Color = ProceduralTacticsArena.get_shared_neighbor_haze_material().albedo_color
	_haze_color.color = Color(haze.r, haze.g, haze.b, 1.0)
	if _haze_opacity:
		_haze_opacity.value = haze.a


func _reset_style_materials() -> void:
	var outline: ShaderMaterial = ProceduralTacticsArena.get_shared_outline_material()
	outline.set_shader_parameter("outline_enabled", 1.0)
	outline.set_shader_parameter("outline_width", _OUTLINE_DEFAULT_WIDTH)
	outline.set_shader_parameter("outline_color", _OUTLINE_DEFAULT_COLOR)
	var water: ShaderMaterial = ProceduralTacticsArena.get_shared_water_material()
	water.set_shader_parameter("shallow_color", _WATER_DEFAULT_SHALLOW)
	water.set_shader_parameter("deep_color", _WATER_DEFAULT_DEEP)
	water.set_shader_parameter("wave_speed", _WATER_DEFAULT_SPEED)
	water.set_shader_parameter("wave_scale", _WATER_DEFAULT_SCALE)
	ProceduralTacticsArena.get_shared_neighbor_haze_material().albedo_color = _HAZE_DEFAULT_COLOR
	ProceduralTacticsArena.get_shared_water_material().set_shader_parameter("haze_color", _HAZE_DEFAULT_COLOR)


func _reset_camera() -> void:
	var cam: TacticsCamera = _t_cam()
	if cam == null or cam.res == null:
		return
	var combat: float = float(_cam_defaults.get("combat_zoom_factor", _CAM_DEFAULT_COMBAT))
	var explore: float = float(_cam_defaults.get("exploration_zoom_factor", _CAM_DEFAULT_EXPLORE))
	var landscape: float = float(_cam_defaults.get("landscape_zoom_factor", _CAM_DEFAULT_LANDSCAPE))
	cam.res.combat_zoom_factor = combat
	cam.res.exploration_zoom_factor = explore
	cam.res.landscape_zoom_factor = landscape
	if _cam_defaults.has("base_fov") and float(_cam_defaults["base_fov"]) > 0.0:
		cam.res.base_fov = float(_cam_defaults["base_fov"])
	var fov: float = cam.res.get_baseline_fov()
	cam.res.target_fov = fov
	cam.res.current_fov = fov
	cam.cam_node.fov = fov


func _dump() -> void:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("--- Lighting dump ---")
	if _bound_light:
		lines.append("SUN  energy=%.2f  specular=%.2f  color=%s" % [_bound_light.light_energy, _bound_light.light_specular, _bound_light.light_color])
		lines.append("SUN  pitch=%.1f  yaw=%.1f  rot=%s" % [_bound_light.rotation_degrees.x, _bound_light.rotation_degrees.y, _bound_light.rotation_degrees])
		lines.append("SHADOW  on=%s  blur=%.2f  dist=%.1f" % [_bound_light.shadow_enabled, _bound_light.shadow_blur, _bound_light.directional_shadow_max_distance])
	if _env:
		lines.append("AMBIENT  source=%d  energy=%.2f  color=%s" % [_env.ambient_light_source, _env.ambient_light_energy, _env.ambient_light_color])
		lines.append("FOG  on=%s  density=%.4f  energy=%.2f  height=%.2f  hden=%.2f  color=%s" % [_env.fog_enabled, _env.fog_density, _env.fog_light_energy, _env.fog_height, _env.fog_height_density, _env.fog_light_color])
		lines.append("GLOW  on=%s  intensity=%.2f  bloom=%.2f  hdr=%.2f  blend=%d" % [_env.glow_enabled, _env.glow_intensity, _env.glow_bloom, _env.glow_hdr_threshold, _env.glow_blend_mode])
		lines.append("TONE  mode=%d  exposure=%.2f  white=%.2f" % [_env.tonemap_mode, _env.tonemap_exposure, _env.tonemap_white])
		lines.append("GRADE  on=%s  bright=%.2f  contrast=%.2f  sat=%.2f" % [_env.adjustment_enabled, _env.adjustment_brightness, _env.adjustment_contrast, _env.adjustment_saturation])
		lines.append("BG    clear=%s" % _env.background_color)
	if _quad_mat:
		lines.append("QUAD  albedo=%s" % _quad_mat.albedo_color)
	var outline: ShaderMaterial = ProceduralTacticsArena.get_shared_outline_material()
	lines.append("OUTLINE  on=%s  width=%.3f  color=%s" % [float(outline.get_shader_parameter("outline_enabled")) >= 0.5, float(outline.get_shader_parameter("outline_width")), outline.get_shader_parameter("outline_color")])
	var water: ShaderMaterial = ProceduralTacticsArena.get_shared_water_material()
	lines.append("WATER  shallow=%s  deep=%s  speed=%.2f  scale=%.2f" % [water.get_shader_parameter("shallow_color"), water.get_shader_parameter("deep_color"), float(water.get_shader_parameter("wave_speed")), float(water.get_shader_parameter("wave_scale"))])
	var haze: Color = ProceduralTacticsArena.get_shared_neighbor_haze_material().albedo_color
	lines.append("HAZE  color=(%.4f, %.4f, %.4f)  opacity=%.2f  tint=%s" % [haze.r, haze.g, haze.b, haze.a, haze])
	var arena: ProceduralTacticsArena = _find_arena()
	if arena:
		lines.append("LAND  on=%s  neighbors=%s  extent=%.0f  surface=%.2f  hole=%.1f" % [arena.distant_landscape_enabled, arena.distant_landscape_include_neighbors, arena.distant_landscape_extent, arena.distant_landscape_surface_height, arena.distant_landscape_hole_margin])
		lines.append("LAND  skirt_end=%.1f  hills=%.1f-%.1f  peaks=%.1f-%.1f" % [arena.distant_landscape_skirt_end, arena.distant_landscape_hills_start, arena.distant_landscape_hills_end, arena.distant_landscape_peaks_start, arena.distant_landscape_peaks_end])
		lines.append("LAND  skirt_h=%.2f  hills_h=%.2f  peaks_h=%.2f" % [arena.distant_landscape_skirt_height, arena.distant_landscape_hills_height, arena.distant_landscape_peaks_height])
		lines.append("LAND  grass=%s  tip=%s  rock=%s  snow=%s  fill=%s" % [arena.distant_landscape_grass_color, arena.distant_landscape_grass_tip_color, arena.distant_landscape_rock_color, arena.distant_landscape_snow_color, arena.map_placeholder_color])
	var cam: TacticsCamera = _t_cam()
	if cam and cam.res:
		lines.append("CAMERA  fov=%.1f  base=%.1f  combat=%.2f  explore=%.2f  landscape=%.2f" % [cam.res.current_fov, cam.res.base_fov, cam.res.combat_zoom_factor, cam.res.exploration_zoom_factor, cam.res.landscape_zoom_factor])
	var text: String = "\n".join(lines)
	DisplayServer.clipboard_set(text)
	print(text)
	_status.text = "Copied to clipboard"
