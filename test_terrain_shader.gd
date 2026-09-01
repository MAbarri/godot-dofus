extends SceneTree

func _initialize() -> void:
	var shader: Shader = load("res://data/shaders/terrain.gdshader")
	if shader == null:
		printerr("FAIL  terrain.gdshader failed to load")
		quit(1)
		return
	var mat: ShaderMaterial = load("res://data/models/world/terrain/terrain_mat.tres")
	if mat == null or mat.shader == null:
		printerr("FAIL  terrain_mat.tres failed to load")
		quit(1)
		return
	for key: String in ["noise_scale", "variation_strength", "grass_light", "grass_dark", "path_color", "path_blend_softness"]:
		if mat.get_shader_parameter(key) == null:
			printerr("FAIL  missing shader param ", key)
			quit(1)
			return
	var arena_script: GDScript = load("res://data/modules/tactics/level/arena/procedural_arena.gd")
	var arena: Node = arena_script.new()
	var grass: MeshInstance3D = arena.call("_make_floor_mesh", 0, Vector4(1.0, 0.0, 0.0, 0.0))
	if not (grass.material_overlay is ShaderMaterial):
		printerr("FAIL  floor is not using terrain overlay")
		quit(1)
		return
	if grass.get_instance_shader_parameter("path_amount") != 0.0:
		printerr("FAIL  grass path_amount should be 0")
		quit(1)
		return
	var floor_colors: Array = arena_script.FLOOR_COLORS
	var base: StandardMaterial3D = grass.material_override as StandardMaterial3D
	if base == null or base.albedo_color != floor_colors[0]:
		printerr("FAIL  grass color should preserve FLOOR_COLORS[0]")
		quit(1)
		return
	var walk: MeshInstance3D = arena.call("_make_walkway_mesh")
	if walk.get_instance_shader_parameter("path_amount") != 1.0:
		printerr("FAIL  walkway path_amount should be 1")
		quit(1)
		return
	var high: MeshInstance3D = arena.call("_make_floor_mesh", 3)
	var high_base: StandardMaterial3D = high.material_override as StandardMaterial3D
	if high_base == null or high_base.albedo_color != floor_colors[3]:
		printerr("FAIL  height colors should still use FLOOR_COLORS")
		quit(1)
		return
	var nature_entry := {
		"model": "grass",
		"pack": "nature_kit",
		"layer": "prop",
		"rotation": 0,
	}
	if not bool(arena.call("_decoration_uses_terrain_overlay", nature_entry)):
		printerr("FAIL  nature_kit props should use terrain overlay")
		quit(1)
		return
	var wall_entry := {
		"model": "wall",
		"pack": "mini_arena",
		"layer": "prop",
		"rotation": 0,
	}
	if bool(arena.call("_decoration_uses_terrain_overlay", wall_entry)):
		printerr("FAIL  mini_arena props should not use terrain overlay")
		quit(1)
		return
	print("OK  terrain shader")
	quit(0)
