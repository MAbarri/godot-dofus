extends SceneTree

func _initialize() -> void:
	var ok := true
	var half_00: Vector2 = ExplorationMapLayouts.get_half_extent(Vector2i(0, 0))
	if half_00 == Vector2.ZERO:
		printerr("FAIL 0_0 half_extent missing")
		ok = false
	else:
		print("OK  0_0 half_extent=", half_00)
	var half_10: Vector2 = ExplorationMapLayouts.get_half_extent(Vector2i(1, 0))
	if half_10 == Vector2.ZERO:
		printerr("FAIL 1_0 half_extent missing")
		ok = false
	else:
		print("OK  1_0 half_extent=", half_10)
	var east: Vector3 = ExplorationMapLayouts.neighbor_origin_offset(Vector2i(0, 0), Vector2i(1, 0))
	var expected_east_x: float = half_00.x + ExplorationMapLayouts.TILE_SIZE + half_10.x
	if not is_equal_approx(east.x, expected_east_x) or not is_equal_approx(east.z, 0.0):
		printerr("FAIL east offset=", east, " expected x=", expected_east_x)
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

	var all_maps: Array[Vector2i] = ExplorationMapLayouts.list_map_coords()
	if all_maps.size() < 8:
		printerr("FAIL expected many maps, got ", all_maps.size())
		ok = false
	else:
		print("OK  list_map_coords count=", all_maps.size())
	var far: Vector3 = ExplorationMapLayouts.world_origin_offset(Vector2i(0, 0), Vector2i(2, 0))
	var step1: Vector3 = ExplorationMapLayouts.neighbor_origin_offset(Vector2i(0, 0), Vector2i(1, 0))
	var step2: Vector3 = ExplorationMapLayouts.neighbor_origin_offset(Vector2i(1, 0), Vector2i(2, 0))
	if not far.is_equal_approx(step1 + step2):
		printerr("FAIL world offset should chain adjacent steps far=", far, " sum=", step1 + step2)
		ok = false
	else:
		print("OK  world_origin_offset chains")
	var arena: ProceduralTacticsArena = load("res://assets/maps/exploration/arena/procedural_arena.tscn").instantiate()
	var chunk: Node3D = arena.create_visual_chunk(Vector2i(1, 0))
	var floors: Node = chunk.get_node_or_null("Floors")
	if floors == null or floors.get_child_count() == 0:
		printerr("FAIL visual chunk has no floors")
		ok = false
	else:
		print("OK  visual chunk floors=", floors.get_child_count())
	if chunk.get_node_or_null("Actors") != null:
		printerr("FAIL visual chunk should not load actors")
		ok = false
	else:
		print("OK  visual chunk has no actors")
	var lights: Node = chunk.get_node_or_null("TileLights")
	if lights == null:
		print("OK  visual chunk lights optional (none authored)")
	else:
		print("OK  visual chunk lights=", lights.get_child_count())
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
	var host: Node3D = Node3D.new()
	arena.map_coords = Vector2i(0, 0)
	arena.spawn_neighbor_previews(host)
	var root: Node = host.get_node_or_null("NeighborMaps")
	var preview_count: int = 0 if root == null else root.get_child_count()
	if preview_count < all_maps.size() - 1:
		printerr("FAIL expected all other maps as previews, got ", preview_count)
		ok = false
	else:
		print("OK  spawn_neighbor_previews count=", preview_count)
	host.free()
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
