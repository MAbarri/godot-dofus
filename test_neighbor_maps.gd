extends SceneTree

func _initialize() -> void:
	var ok := true
	var half_00: Vector2 = ExplorationMapLayouts.get_half_extent(Vector2i(0, 0))
	if not is_equal_approx(half_00.x, 8.5) or not is_equal_approx(half_00.y, 8.5):
		printerr("FAIL 0_0 half_extent=", half_00, " expected (8.5, 8.5)")
		ok = false
	else:
		print("OK  0_0 half_extent=", half_00)
	var half_10: Vector2 = ExplorationMapLayouts.get_half_extent(Vector2i(1, 0))
	if not is_equal_approx(half_10.x, 6.5) or not is_equal_approx(half_10.y, 6.5):
		printerr("FAIL 1_0 half_extent=", half_10, " expected (6.5, 6.5)")
		ok = false
	else:
		print("OK  1_0 half_extent=", half_10)
	var east: Vector3 = ExplorationMapLayouts.neighbor_origin_offset(Vector2i(0, 0), Vector2i(1, 0))
	if not is_equal_approx(east.x, 16.0) or not is_equal_approx(east.z, 0.0):
		printerr("FAIL east offset=", east, " expected x=16 z=0")
		ok = false
	else:
		print("OK  east offset=", east)
	var west_tile_x: float = east.x - half_10.x
	var east_tile_x: float = half_00.x
	if not is_equal_approx(west_tile_x - east_tile_x, ExplorationMapLayouts.TILE_SIZE):
		printerr("FAIL seam gap=", west_tile_x - east_tile_x)
		ok = false
	else:
		print("OK  east seam gap=1")
	var missing: Vector2 = ExplorationMapLayouts.get_half_extent(Vector2i(77, 77))
	if missing != Vector2.ZERO:
		printerr("FAIL missing map should be ZERO")
		ok = false
	else:
		print("OK  missing map half_extent=0")
	if not ExplorationMapLayouts.map_reachable(Vector2i(0, 0), false) or not ExplorationMapLayouts.map_reachable(Vector2i(2, 0), false):
		printerr("FAIL act1 path should be reachable while locked")
		ok = false
	else:
		print("OK  act1 path reachable while locked")
	if ExplorationMapLayouts.map_reachable(Vector2i(0, 1), false) or ExplorationMapLayouts.map_reachable(Vector2i(-2, 0), false):
		printerr("FAIL off-path maps should be blocked while locked")
		ok = false
	else:
		print("OK  off-path maps blocked while locked")
	if not ExplorationMapLayouts.map_reachable(Vector2i(-2, 0), true):
		printerr("FAIL -2_0 should be reachable after unlock")
		ok = false
	else:
		print("OK  -2_0 reachable after unlock")

	var arena: ProceduralTacticsArena = load("res://assets/maps/exploration/arena/procedural_arena.tscn").instantiate()
	var chunk: Node3D = arena.create_visual_chunk(Vector2i(1, 0))
	var floors: Node = chunk.get_node_or_null("Floors")
	if floors == null or floors.get_child_count() == 0:
		printerr("FAIL visual chunk has no floors")
		ok = false
	else:
		print("OK  visual chunk floors=", floors.get_child_count())
	var sample: MeshInstance3D = _find_mesh(chunk)
	if sample == null or sample.material_overlay == null:
		printerr("FAIL neighbor haze overlay missing")
		ok = false
	else:
		print("OK  neighbor haze overlay applied")
	if chunk.process_mode != Node.PROCESS_MODE_DISABLED:
		printerr("FAIL chunk should be process-disabled")
		ok = false
	else:
		print("OK  chunk process disabled")
	arena.free()
	chunk.free()

	if ok:
		print("\nAll neighbor map tests PASSED")
		quit(0)
	else:
		printerr("\nSome neighbor map tests FAILED")
		quit(1)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child: Node in node.get_children():
		var found: MeshInstance3D = _find_mesh(child)
		if found:
			return found
	return null
