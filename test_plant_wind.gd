extends SceneTree


func _initialize() -> void:
	var shader: Shader = load("res://data/shaders/plant_wind.gdshader")
	if shader == null:
		printerr("FAIL  plant_wind.gdshader missing")
		quit(1)
		return
	var code: String = FileAccess.get_file_as_string("res://data/shaders/plant_wind.gdshader")
	if not code.contains("wind_strength") or not code.contains("sway_strength"):
		printerr("FAIL  plant wind uniforms missing")
		quit(1)
		return
	var arena_script: GDScript = load("res://data/modules/tactics/level/arena/procedural_arena.gd")
	var arena: Node = arena_script.new()
	var grass_entry := {"model": "grass", "pack": "nature_kit", "layer": "prop"}
	var tree_entry := {"model": "tree_default", "pack": "nature_kit", "layer": "prop"}
	var rock_entry := {"model": "cliff_block_rock", "pack": "nature_kit", "layer": "prop"}
	var wall_entry := {"model": "wall", "pack": "mini_arena", "layer": "prop"}
	if not bool(arena.call("_decoration_uses_plant_wind", grass_entry)):
		printerr("FAIL  grass should use plant wind")
		quit(1)
		return
	if bool(arena.call("_decoration_uses_plant_wind", tree_entry)):
		printerr("FAIL  trees should not use plant wind")
		quit(1)
		return
	if bool(arena.call("_decoration_uses_plant_wind", rock_entry)):
		printerr("FAIL  rocks should not use plant wind")
		quit(1)
		return
	if bool(arena.call("_decoration_uses_plant_wind", wall_entry)):
		printerr("FAIL  mini_arena should not use plant wind")
		quit(1)
		return
	if not ResourceLoader.exists("res://assets/models/kenney_nature_kit/grass.glb"):
		printerr("FAIL  grass.glb missing")
		quit(1)
		return
	var grass: Node3D = load("res://assets/models/kenney_nature_kit/grass.glb").instantiate()
	root.add_child(grass)
	arena.call("_apply_plant_wind_tree", grass)
	var found := false
	for node: Node in grass.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() < 1:
			continue
		var mat: Material = mi.get_active_material(0)
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader == shader:
			found = true
			break
	grass.free()
	arena.free()
	if not found:
		printerr("FAIL  plant wind material not applied")
		quit(1)
		return
	print("OK  plant wind")
	quit(0)
