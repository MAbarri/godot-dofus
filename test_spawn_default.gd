extends SceneTree

func _initialize() -> void:
	var arena: ProceduralTacticsArena = load("res://assets/maps/exploration/arena/procedural_arena.tscn").instantiate()
	arena.map_coords = Vector2i(1, 0)
	arena._generate_tiles()
	var tiles: Node = arena.get_node("Tiles")
	var found := false
	for tile: Node in tiles.get_children():
		if tile.is_in_group("spawn_default"):
			found = true
			print("OK  1_0 spawn_default at ", (tile as Node3D).position, " tiles=", tiles.get_child_count())
			break
	arena.free()
	if not found:
		printerr("FAIL 1_0 has no spawn_default (center is a gap)")
		quit(1)
		return
	print("All spawn_default fallback tests PASSED")
	quit(0)
