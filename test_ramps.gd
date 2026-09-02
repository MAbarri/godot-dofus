extends SceneTree

const MAP_PATH := "res://data/models/world/exploration/maps/77_77.json"
const COORDS := Vector2i(77, 77)


func _initialize() -> void:
	var ok := true
	_write_map()
	var arena: ProceduralTacticsArena = load("res://assets/maps/exploration/arena/procedural_arena.tscn").instantiate()
	arena.map_coords = COORDS
	arena._generate_tiles()
	var tiles: Node = arena.get_node("Tiles")
	var ramp_tile: Node3D = null
	for tile: Node in tiles.get_children():
		if tile.get_meta("is_ramp", false):
			ramp_tile = tile as Node3D
			break
	if ramp_tile == null:
		printerr("FAIL no ramp tile generated")
		ok = false
	else:
		print("OK  ramp tile at ", ramp_tile.position)
		if not is_equal_approx(ramp_tile.position.y, 0.5):
			printerr("FAIL ramp mid Y=", ramp_tile.position.y, " expected 0.5")
			ok = false
		else:
			print("OK  ramp stand height is midpoint")
		if int(ramp_tile.get_meta("ramp_from", -1)) != 0 or int(ramp_tile.get_meta("ramp_to", -1)) != 2:
			printerr("FAIL ramp from/to meta")
			ok = false
		else:
			print("OK  ramp from/to meta")
		if str(ramp_tile.get_meta("ramp_dir", "")) != "east":
			printerr("FAIL ramp dir meta")
			ok = false
		else:
			print("OK  ramp dir=east")
		if ramp_tile.mesh == null or ramp_tile.mesh.get_surface_count() == 0:
			printerr("FAIL ramp plane mesh empty")
			ok = false
		else:
			print("OK  ramp plane mesh")
	var chunk: Node3D = arena.create_visual_chunk(COORDS)
	var floors: Node = chunk.get_node_or_null("Floors")
	if floors == null or floors.get_child_count() == 0:
		printerr("FAIL visual chunk missing floors")
		ok = false
	else:
		var found_ramp_floor := false
		for child: Node in floors.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh is ArrayMesh:
				found_ramp_floor = true
			for nested: Node in child.get_children():
				if nested is MeshInstance3D and (nested as MeshInstance3D).mesh is ArrayMesh:
					found_ramp_floor = true
		if not found_ramp_floor:
			printerr("FAIL visual chunk has no ramp ArrayMesh")
			ok = false
		else:
			print("OK  visual chunk ramp floor")
	var thumb: ImageTexture = ExplorationMinimap.bake_thumb(COORDS)
	if thumb == null:
		printerr("FAIL ramp map thumb")
		ok = false
	else:
		print("OK  minimap thumb baked")
	arena.free()
	chunk.free()
	_cleanup()
	if ok:
		print("\nAll ramp tests PASSED")
		quit(0)
	else:
		printerr("\nSome ramp tests FAILED")
		quit(1)


func _write_map() -> void:
	var payload := {
		"coords": { "x": 77, "y": 77 },
		"rows": 3,
		"cols": 3,
		"terrain": [[0, 0, 2], [0, 0, 0], [0, 0, 0]],
		"ramps": [{ "row": 0, "col": 1, "dir": "east", "from": 0, "to": 2 }],
		"mobs": [],
		"combat_spawns": { "player": [], "enemy": [] },
		"decorations": [],
	}
	var file: FileAccess = FileAccess.open(MAP_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(payload))
	file.close()


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MAP_PATH))
	ExplorationMapLayouts._cache.erase(COORDS)
	ExplorationMinimap._thumbs.erase(COORDS)
