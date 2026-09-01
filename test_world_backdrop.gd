extends SceneTree

var _frames := 0
var _arena: ProceduralTacticsArena
var _ok := true


func _initialize() -> void:
	var water: Shader = load("res://data/shaders/water.gdshader")
	if water == null:
		_fail("water shader missing")
		quit(1)
		return
	var clouds: Shader = load("res://data/shaders/cloud_layer.gdshader")
	if clouds == null:
		_fail("cloud layer shader missing")
		quit(1)
		return
	var code: String = FileAccess.get_file_as_string("res://data/shaders/water.gdshader")
	if not code.contains("value_noise") or not code.contains("n1") or not code.contains("n2"):
		_fail("water needs two noise layers")
	if not code.contains("fres"):
		_fail("water needs fresnel")
	var mat: ShaderMaterial = ProceduralTacticsArena.get_shared_water_material()
	if mat == null or mat.shader != water:
		_fail("shared water material")
	var shallow: Color = mat.get_shader_parameter("shallow_color")
	if shallow.b < shallow.g or shallow.r > 0.35:
		_fail("water should stay cyan, not green: %s" % shallow)
	var mesh: ArrayMesh = DistantLandscape.build_mesh(Vector2i(0, 0))
	if mesh == null or mesh.get_surface_count() < 1:
		_fail("distant landscape mesh empty")
	else:
		var arr: Array = mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if verts.size() < 12:
			_fail("distant landscape too small: %d" % verts.size())
		else:
			var inside := 0
			var seam := 0
			var half: Vector2 = ExplorationMapLayouts.get_half_extent(Vector2i(0, 0))
			var neighbor_rects: Array[Rect2] = []
			for dir: Vector2i in [
				Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
			]:
				var nc: Vector2i = Vector2i(0, 0) + dir
				if ExplorationMapLayouts.get_map_data(nc) == null:
					continue
				var nh: Vector2 = ExplorationMapLayouts.get_half_extent(nc)
				var no: Vector3 = ExplorationMapLayouts.neighbor_origin_offset(Vector2i(0, 0), nc)
				var ns := Vector2(nh.x * 2.0 + 1.0, nh.y * 2.0 + 1.0)
				neighbor_rects.append(Rect2(Vector2(no.x - ns.x * 0.5, no.z - ns.y * 0.5), ns).grow(1.0))
			for v: Vector3 in verts:
				if absf(v.x) <= half.x and absf(v.z) <= half.y and v.y > 0.2:
					inside += 1
				var on_neighbor := false
				for rect: Rect2 in neighbor_rects:
					if rect.has_point(Vector2(v.x, v.z)):
						on_neighbor = true
						break
				if on_neighbor:
					continue
				var dx: float = maxf(0.0, absf(v.x) - half.x - 0.5)
				var dz: float = maxf(0.0, absf(v.z) - half.y - 0.5)
				var edge_d: float = Vector2(dx, dz).length()
				if edge_d > 0.0 and edge_d < 2.0 and absf(v.y - 0.1) > 0.55:
					seam += 1
			if inside > verts.size() / 20:
				_fail("landscape overlapping playable map: %d" % inside)
			if seam > 24:
				_fail("landscape cliff at map seam: %d" % seam)
			var max_h := -999.0
			var min_h := 999.0
			for v: Vector3 in verts:
				max_h = maxf(max_h, v.y)
				min_h = minf(min_h, v.y)
			if min_h < 0.09:
				_fail("landscape base should stay near surface height: min=%.2f" % min_h)
			if max_h < 16.0:
				_fail("mountains too short: %.2f" % max_h)
			print("OK  landscape verts=", verts.size(), " y=", min_h, "-", max_h)
	_arena = load("res://assets/maps/exploration/arena/procedural_arena.tscn").instantiate()
	_arena.map_coords = Vector2i(0, 0)
	root.add_child(_arena)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	if _arena.serv == null:
		_fail("arena service missing")
		quit(1)
		return true
	_arena.configure_tiles()
	var land: MeshInstance3D = _arena.get_node_or_null("DistantLandscape") as MeshInstance3D
	if land == null:
		_fail("DistantLandscape node missing")
	else:
		print("OK  DistantLandscape attached")
	if land and land.material_overlay != ProceduralTacticsArena.get_shared_neighbor_haze_material():
		_fail("DistantLandscape should use neighbor haze overlay")
	else:
		print("OK  DistantLandscape neighbor haze")
	var layer: MeshInstance3D = _arena.get_node_or_null("CloudLayer") as MeshInstance3D
	if layer == null or layer.position.y < 30.0:
		_fail("CloudLayer should float high above tiles")
	else:
		print("OK  CloudLayer y=", layer.position.y)
	if layer and layer.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		_fail("CloudLayer must not cast shadows")
	_arena.free()
	if _ok:
		print("OK  water + distant landscape + cloud layer")
		quit(0)
	else:
		quit(1)
	return true


func _fail(msg: String) -> void:
	printerr("FAIL  ", msg)
	_ok = false
