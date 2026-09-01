class_name DistantLandscape
extends RefCounted

const GRID := 64
const DEFAULT_EXTENT := 150.0
const STEP := 0.5
const SEAM_Y := -0.12
const GRASS := Color(0.30, 0.52, 0.46)
const ROCK := Color(0.46, 0.40, 0.34)
const SNOW := Color(0.84, 0.87, 0.90)
const DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

static var _material: ShaderMaterial = null
static var _paint_grass: Color = GRASS
static var _paint_grass_tip: Color = Color(0.34, 0.56, 0.42)
static var _paint_rock: Color = ROCK
static var _paint_snow: Color = SNOW


static func make_instance(origin: Vector2i, settings: Dictionary = {}) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "DistantLandscape"
	mesh_instance.mesh = build_mesh(origin, settings)
	mesh_instance.material_override = get_shared_material()
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mesh_instance.extra_cull_margin = 32.0
	return mesh_instance


static func get_shared_material() -> ShaderMaterial:
	if _material:
		return _material
	_material = ShaderMaterial.new()
	_material.shader = load("res://data/shaders/distant_landscape.gdshader")
	return _material


static func _defaults() -> Dictionary:
	return {
		"include_neighbors": true,
		"extent": DEFAULT_EXTENT,
		"hole_margin": -0.3,
		"surface_height": 0.1,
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
	}


static func _with_defaults(settings: Dictionary) -> Dictionary:
	var out: Dictionary = _defaults()
	for key: Variant in settings:
		out[key] = settings[key]
	return out


static func _extent(cfg: Dictionary) -> float:
	return maxf(0.0, float(cfg.get("extent", DEFAULT_EXTENT)))


static func build_mesh(origin: Vector2i, settings: Dictionary = {}) -> ArrayMesh:
	var cfg: Dictionary = _with_defaults(settings)
	var extent: float = _extent(cfg)
	if extent <= 0.0:
		return ArrayMesh.new()
	_paint_grass = cfg.get("grass_color", GRASS) as Color
	_paint_grass_tip = cfg.get("grass_tip_color", Color(0.34, 0.56, 0.42)) as Color
	_paint_rock = cfg.get("rock_color", ROCK) as Color
	_paint_snow = cfg.get("snow_color", SNOW) as Color
	var maps: Array[Dictionary] = _collect_maps(origin, cfg)
	var holes: Array[Rect2] = []
	for entry: Dictionary in maps:
		holes.append(entry.rect)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell: float = (extent * 2.0) / float(GRID - 1)
	for iz: int in range(GRID - 1):
		for ix: int in range(GRID - 1):
			var x0: float = -extent + float(ix) * cell
			var z0: float = -extent + float(iz) * cell
			var x1: float = x0 + cell
			var z1: float = z0 + cell
			var p00 := Vector2(x0, z0)
			var p10 := Vector2(x1, z0)
			var p01 := Vector2(x0, z1)
			var p11 := Vector2(x1, z1)
			var in00 := _dist_outside(p00, holes) <= 0.0
			var in10 := _dist_outside(p10, holes) <= 0.0
			var in01 := _dist_outside(p01, holes) <= 0.0
			var in11 := _dist_outside(p11, holes) <= 0.0
			if in00 and in10 and in01 and in11:
				continue
			var v00 := _make_vert(p00, in00, origin, holes, cfg)
			var v10 := _make_vert(p10, in10, origin, holes, cfg)
			var v01 := _make_vert(p01, in01, origin, holes, cfg)
			var v11 := _make_vert(p11, in11, origin, holes, cfg)
			_emit_tri(st, v00, v01, v10)
			_emit_tri(st, v10, v01, v11)
	return st.commit()


static func _surface_y(cfg: Dictionary) -> float:
	return float(cfg.get("surface_height", 2.0 * ExplorationMapLayouts.HEIGHT_STEP))


static func _make_vert(p: Vector2, inside: bool, origin: Vector2i, holes: Array[Rect2], cfg: Dictionary) -> Vector3:
	if inside:
		var edge: Vector2 = _project_to_hole_edge(p, holes)
		return Vector3(edge.x, _surface_y(cfg), edge.y)
	return Vector3(p.x, _height_at(p, origin, holes, cfg), p.y)


static func _collect_maps(origin: Vector2i, cfg: Dictionary) -> Array[Dictionary]:
	var maps: Array[Dictionary] = []
	_push_map(maps, origin, origin, cfg)
	if bool(cfg.get("include_neighbors", true)):
		for coords: Vector2i in ExplorationMapLayouts.list_map_coords():
			if coords == origin:
				continue
			_push_map(maps, origin, coords, cfg)
	return maps


static func _push_map(maps: Array[Dictionary], from_coords: Vector2i, to_coords: Vector2i, cfg: Dictionary) -> void:
	var data: Variant = ExplorationMapLayouts.get_map_data(to_coords)
	if data == null or not (data is Dictionary):
		return
	var rect: Rect2 = _map_rect(from_coords, to_coords)
	if rect.size == Vector2.ZERO:
		return
	var margin: float = float(cfg.get("hole_margin", 0.05))
	var origin: Vector3 = Vector3.ZERO
	if from_coords != to_coords:
		origin = ExplorationMapLayouts.world_origin_offset(from_coords, to_coords)
	maps.append({
		"coords": to_coords,
		"rect": rect.grow(margin),
		"rows": int(data.get("rows", 0)),
		"cols": int(data.get("cols", 0)),
		"terrain": data.get("terrain"),
		"origin": origin,
		"half": ExplorationMapLayouts.get_half_extent(to_coords),
	})


static func _map_rect(from_coords: Vector2i, to_coords: Vector2i) -> Rect2:
	var half: Vector2 = ExplorationMapLayouts.get_half_extent(to_coords)
	if half == Vector2.ZERO:
		return Rect2()
	var origin := Vector3.ZERO
	if from_coords != to_coords:
		origin = ExplorationMapLayouts.world_origin_offset(from_coords, to_coords)
	var size := Vector2(half.x * 2.0 + ExplorationMapLayouts.TILE_SIZE, half.y * 2.0 + ExplorationMapLayouts.TILE_SIZE)
	return Rect2(Vector2(origin.x - size.x * 0.5, origin.z - size.y * 0.5), size)


static func _dist_outside(p: Vector2, holes: Array[Rect2]) -> float:
	if holes.is_empty():
		return DEFAULT_EXTENT
	var best := 1.0e9
	for rect: Rect2 in holes:
		best = minf(best, _dist_to_rect(p, rect))
	return best


static func _dist_to_rect(p: Vector2, rect: Rect2) -> float:
	if rect.has_point(p):
		return 0.0
	var dx := 0.0
	if p.x < rect.position.x:
		dx = rect.position.x - p.x
	elif p.x > rect.end.x:
		dx = p.x - rect.end.x
	var dy := 0.0
	if p.y < rect.position.y:
		dy = rect.position.y - p.y
	elif p.y > rect.end.y:
		dy = p.y - rect.end.y
	return Vector2(dx, dy).length()


static func _project_to_hole_edge(p: Vector2, holes: Array[Rect2]) -> Vector2:
	var best := p
	var best_d := 1.0e9
	for rect: Rect2 in holes:
		if not rect.has_point(p):
			continue
		var edge: Vector2 = _closest_rect_edge(p, rect)
		var d: float = p.distance_squared_to(edge)
		if d < best_d:
			best_d = d
			best = edge
	return best


static func _closest_rect_edge(p: Vector2, rect: Rect2) -> Vector2:
	var dl: float = p.x - rect.position.x
	var dr: float = rect.end.x - p.x
	var dt: float = p.y - rect.position.y
	var db: float = rect.end.y - p.y
	var m: float = minf(minf(dl, dr), minf(dt, db))
	if is_equal_approx(m, dl):
		return Vector2(rect.position.x, clampf(p.y, rect.position.y, rect.end.y))
	if is_equal_approx(m, dr):
		return Vector2(rect.end.x, clampf(p.y, rect.position.y, rect.end.y))
	if is_equal_approx(m, dt):
		return Vector2(clampf(p.x, rect.position.x, rect.end.x), rect.position.y)
	return Vector2(clampf(p.x, rect.position.x, rect.end.x), rect.end.y)


static func _nearest_map(p: Vector2, maps: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 1.0e9
	for entry: Dictionary in maps:
		var d: float = _dist_to_rect(p, entry.rect)
		if d < best_d:
			best_d = d
			best = entry
	return best


static func _border_base_y(p: Vector2, maps: Array[Dictionary]) -> float:
	var entry: Dictionary = _nearest_map(p, maps)
	if entry.is_empty():
		return 0.0
	var rect: Rect2 = entry.rect
	var q := Vector2(
		clampf(p.x, rect.position.x, rect.end.x),
		clampf(p.y, rect.position.y, rect.end.y)
	)
	var terrain: Variant = entry.terrain
	if not (terrain is Array) or terrain.is_empty():
		return 0.0
	var rows: int = int(entry.rows)
	var cols: int = int(entry.cols)
	if rows <= 0 or cols <= 0:
		return 0.0
	var origin: Vector3 = entry.origin
	var half: Vector2 = entry.half
	var col: int = clampi(int(round((q.x - origin.x + half.x) / ExplorationMapLayouts.TILE_SIZE)), 0, cols - 1)
	var row: int = clampi(int(round((q.y - origin.z + half.y) / ExplorationMapLayouts.TILE_SIZE)), 0, rows - 1)
	var row_data: Variant = terrain[row]
	if not (row_data is Array) or col >= row_data.size():
		return 0.0
	var level: int = int(row_data[col])
	if level < 0:
		return 0.0
	return float(level) * ExplorationMapLayouts.HEIGHT_STEP


static func _height_at(p: Vector2, origin: Vector2i, holes: Array[Rect2], cfg: Dictionary) -> float:
	var dist: float = _dist_outside(p, holes)
	var base: float = _surface_y(cfg)
	if dist <= 0.0:
		return base
	var wx: float = p.x + float(origin.x) * 24.0
	var wz: float = p.y + float(origin.y) * 24.0
	var n: float = _fbm(Vector2(wx, wz) * 0.038)
	var n2: float = _fbm(Vector2(wx, wz) * 0.09 + Vector2(8.0, 3.0))
	var n3: float = _fbm(Vector2(wx, wz) * 0.021 + Vector2(4.2, 15.6))
	var ridge: float = 1.0 - absf(_fbm(Vector2(wx, wz) * 0.015 + Vector2(19.0, 7.0)) * 2.0 - 1.0)
	var ridge2: float = 1.0 - absf(_fbm(Vector2(wx, wz) * 0.027 + Vector2(3.1, 22.4)) * 2.0 - 1.0)
	var massif: float = maxf(pow(ridge, 1.15), pow(ridge2, 2.1) * 0.92)
	var spikes: float = pow(ridge2, 3.2) * pow(ridge, 1.1)
	var skirt_end: float = maxf(0.5, float(cfg.get("skirt_end", 6.0)))
	var hills_start: float = float(cfg.get("hills_start", 1.0))
	var hills_end: float = maxf(hills_start + 0.5, float(cfg.get("hills_end", 16.0)))
	var peaks_start: float = float(cfg.get("peaks_start", 10.0))
	var peaks_end: float = maxf(peaks_start + 0.5, float(cfg.get("peaks_end", 40.0)))
	var skirt_h: float = float(cfg.get("skirt_height", 2.2))
	var hills_h: float = float(cfg.get("hills_height", 3.5))
	var peaks_h: float = float(cfg.get("peaks_height", 8.0))
	var skirt: float = smoothstep(0.0, skirt_end, dist) * (skirt_h * (0.35 + n * 0.45 + n2 * 0.2))
	var hills: float = smoothstep(hills_start, hills_end, dist) * (hills_h * (0.12 + n * 0.5 + n3 * 0.38))
	var peak_fade: float = smoothstep(peaks_start, peaks_end, dist)
	var peaks: float = peak_fade * peaks_h * (massif * 0.78 + spikes * 0.55)
	var lift: float = skirt + hills + peaks
	return base + floor(lift / STEP + 0.001) * STEP


static func _emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() < 0.00001:
		return
	n = n.normalized()
	var col: Color = _face_color(n, (a.y + b.y + c.y) * 0.3333)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(c)


static func _face_color(normal: Vector3, height: float) -> Color:
	if height < 2.4:
		var tint: float = clampf((height - 1.0) * 0.1, 0.0, 0.12)
		return _paint_grass.lerp(_paint_grass_tip, tint)
	var slope: float = 1.0 - clampf(normal.y * 1.15, 0.0, 1.0)
	var col: Color = _paint_grass.lerp(_paint_rock, clampf(slope * 1.05 + smoothstep(4.0, 16.0, height) * 0.45, 0.0, 1.0))
	col = col.lerp(_paint_snow, smoothstep(14.0, 28.0, height) * clampf(normal.y + 0.15, 0.0, 1.0))
	return col


static func _hash(p: Vector2) -> float:
	var n: float = sin(p.dot(Vector2(127.1, 311.7))) * 43758.5453
	return n - floor(n)


static func _noise(p: Vector2) -> float:
	var i := Vector2(floor(p.x), floor(p.y))
	var f := Vector2(p.x - i.x, p.y - i.y)
	f = f * f * (Vector2(3.0, 3.0) - 2.0 * f)
	var a: float = _hash(i)
	var b: float = _hash(i + Vector2(1.0, 0.0))
	var c: float = _hash(i + Vector2(0.0, 1.0))
	var d: float = _hash(i + Vector2(1.0, 1.0))
	return lerpf(lerpf(a, b, f.x), lerpf(c, d, f.x), f.y)


static func _fbm(p: Vector2) -> float:
	return _noise(p) * 0.55 + _noise(p * 2.07 + Vector2(11.2, 4.8)) * 0.30 + _noise(p * 4.13 + Vector2(3.3, 17.9)) * 0.15
