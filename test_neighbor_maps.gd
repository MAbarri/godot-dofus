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
	if floors == null:
		printerr("FAIL visual chunk missing Floors node")
		ok = false
	else:
		print("OK  visual chunk floors node children=", floors.get_child_count())
	if chunk.get_node_or_null("Actors") != null:
		printerr("FAIL visual chunk should not load actors")
		ok = false
	else:
		print("OK  visual chunk has no actors")
	var lights: Node = chunk.get_node_or_null("TileLights")
	if lights == null or lights.get_child_count() == 0:
		printerr("FAIL visual chunk should spawn authored tile lights")
		ok = false
	else:
		print("OK  visual chunk lights=", lights.get_child_count())
	var decorations: Node = chunk.get_node_or_null("Decorations")
	var mm_count: int = _count_multimesh(decorations)
	if mm_count <= 0:
		printerr("FAIL visual chunk decorations should be MultiMesh")
		ok = false
	else:
		print("OK  visual chunk decoration multimeshes=", mm_count)
	var packed_roots: int = _count_packed_roots(decorations)
	if packed_roots > 0:
		printerr("FAIL visual chunk still instantiates GLB roots=", packed_roots)
		ok = false
	else:
		print("OK  visual chunk has no GLB scene roots")
	var haze_geom: GeometryInstance3D = _find_haze_geom(chunk)
	if haze_geom == null:
		printerr("FAIL neighbor haze overlay missing")
		ok = false
	else:
		print("OK  neighbor haze overlay applied")
	if chunk.process_mode != Node.PROCESS_MODE_DISABLED:
		printerr("FAIL chunk should be process-disabled")
		ok = false
	else:
		print("OK  chunk process disabled")
	var far_same: Node3D = arena.create_visual_chunk(Vector2i(1, 0), true)
	var far_mm: int = _count_multimesh(far_same.get_node_or_null("Decorations"))
	if far_mm > mm_count:
		printerr("FAIL far lod should not add decoration surfaces near=", mm_count, " far=", far_mm)
		ok = false
	else:
		print("OK  far lod decoration multimeshes=", far_mm, " near=", mm_count)
	var far_vis: GeometryInstance3D = _find_geom(far_same)
	if far_vis == null or far_vis.visibility_range_end <= 0.0:
		printerr("FAIL far lod should set visibility_range_end")
		ok = false
	else:
		print("OK  far lod visibility_range_end=", far_vis.visibility_range_end)
	var far_light: Light3D = _find_light(far_same)
	if far_light == null or not far_light.distance_fade_enabled:
		printerr("FAIL far lod lights should distance-fade")
		ok = false
	else:
		print("OK  far lod light distance fade")
	var placeholder: GeometryInstance3D = far_same.get_node_or_null("MapPlaceholder") as GeometryInstance3D
	if placeholder == null:
		printerr("FAIL far lod should keep a map placeholder")
		ok = false
	elif placeholder.visibility_range_end > 0.0:
		printerr("FAIL map placeholder should not cull with far lod")
		ok = false
	elif placeholder.visibility_range_begin <= 0.0:
		printerr("FAIL map placeholder should appear after far lod culls")
		ok = false
	elif placeholder.position.y >= 0.0:
		printerr("FAIL map placeholder should sit below water")
		ok = false
	else:
		print("OK  far lod map placeholder")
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
	far_same.free()
	arena.free()
	chunk.free()

	if ok:
		print("\nAll neighbor map tests PASSED")
		quit(0)
	else:
		printerr("\nSome neighbor map tests FAILED")
		quit(1)


func _count_multimesh(node: Node) -> int:
	if node == null:
		return 0
	var count: int = 0
	if node is MultiMeshInstance3D and node.name != "Water":
		count += 1
	for child: Node in node.get_children():
		count += _count_multimesh(child)
	return count


func _count_packed_roots(node: Node) -> int:
	if node == null:
		return 0
	var count: int = 0
	if node.scene_file_path != "":
		count += 1
	for child: Node in node.get_children():
		count += _count_packed_roots(child)
	return count


func _find_haze_geom(node: Node) -> GeometryInstance3D:
	if node is GeometryInstance3D:
		var geom: GeometryInstance3D = node as GeometryInstance3D
		if geom.material_overlay == ProceduralTacticsArena.get_shared_neighbor_haze_material():
			return geom
	for child: Node in node.get_children():
		var found: GeometryInstance3D = _find_haze_geom(child)
		if found:
			return found
	return null


func _find_geom(node: Node) -> GeometryInstance3D:
	if node is GeometryInstance3D:
		return node as GeometryInstance3D
	for child: Node in node.get_children():
		var found: GeometryInstance3D = _find_geom(child)
		if found:
			return found
	return null


func _find_light(node: Node) -> Light3D:
	if node is Light3D:
		return node as Light3D
	for child: Node in node.get_children():
		var found: Light3D = _find_light(child)
		if found:
			return found
	return null
