class_name ExplorationMapLayouts
extends RefCounted
## Static data source for procedural exploration maps.
##
## Each map is a plain 2D grid of integers, stored as a JSON file at
## [code]res://data/models/world/exploration/maps/{x}_{y}.json[/code] -- this is
## the file you edit (by hand, or via the browser-based map editor tool in
## [code]tools/map-editor/[/code]) to change what a map looks like. No Blender,
## no scene editing, no GDScript editing needed.
##
## JSON file shape:[br]
## [codeblock]
## {
##   "coords": { "x": 0, "y": 0 },
##   "level_min": 1,
##   "level_max": 1,
##   "rows": 10,
##   "cols": 10,
##   "terrain": [[0, 0, ...], ...],
##   "mobs": [],
##   "combat_spawns": { "player": [], "enemy": [] },
##   "decorations": [ { "row", "col", "model", "rotation", "layer", "pack",
##                      "elevation", "scale", "nudge_e", "nudge_n" } ],
##   "ramps": [ { "row": 5, "col": 3, "dir": "east", "from": 0, "to": 2 } ]
## }
## [/codeblock]
##
## Grid key (the [code]terrain[/code] field):[br]
## [b]-1[/b] = no tile (a gap/pit -- nothing there, pawn cannot walk onto it)[br]
## [b] 0[/b] = ground level[br]
## [b] 1[/b] = +1 step (see [constant HEIGHT_STEP] for world-unit height)[br]
## [b] 2[/b], [b]3[/b], [b]4[/b]... = higher steps[br]
## Optional [code]ramps[/code] array: a full walkable cell whose surface slants from
## [code]from[/code] to [code]to[/code] toward [code]dir[/code] ([code]north/south/east/west[/code]).
## Adjacent cells at different heights with no ramp stay cliffs.[br]
## Optional [code]walkways[/code] array: [code]{ "row", "col", "height" }[/code] marks a
## gap cell as walkable at [code]height[/code] (same units as terrain steps; may be fractional,
## 1 = 0.5m). Terrain stays [code]-1[/code]
## so water/pits show underneath; a TacticsTile is still generated for pathfinding.[br]
## Optional [code]gaps[/code] array: [code]{ "row", "col" }[/code] makes a cell unwalkable
## without changing its terrain height, so decorations keep their elevation.
## Terrain [code]-1[/code] is still a gap (legacy water/pits).[br]
## Optional [code]blocked_edges[/code] array: [code]{ "row", "col", "dir" }[/code] where
## [code]dir[/code] is [code]north/south/east/west[/code]. Blocks movement across that
## side of the cell (and the matching side of the neighbor). The rest of the tile stays
## walkable.[br]
## Optional [code]level_min[/code] / [code]level_max[/code] (ints, default 1):
## wandering mobs and NPC [code]combat_roster[/code] enemies roll a level in
## that inclusive range when combat starts. The character-editor .tres is the
## level-1 kit; [MobLevel] scales HP, attributes, unlocked spells, and XP.[br]
## Optional [code]npcs[/code] array: [code]{ "row", "col", "id", "name", "info",
## "sprite", "dialogue": ["page 1", ...], "stationary": false, "starts_combat": false,
## "combat_roster": ["general", ...] }[/code]. Clicking the NPC in exploration
## opens their conversation. [code]stationary[/code] keeps them on their tile instead of wandering.
## Dialogue pages may use [code]"Speaker :: line"[/code] to change the title per page.
## [code]starts_combat[/code] plus [code]combat_roster[/code] starts a fight on this map after the last page.[br]
## Optional vendor fields: [code]services[/code] ([code]["craft","trade"][/code]), [code]craft_kind[/code] ([code]"equipment"[/code] or [code]"consumable"[/code]), [code]craft_level_max[/code] (recipes/stock at or below this level).[br]
## Optional [code]lights[/code] array: [code]{ "row", "col", "elevation": 0.0, "color": "#ff9e4d",
## "energy": 3.0, "range": 7.0 }[/code]. Omni lights on the tile that only turn on at night.
## [code]elevation[/code] is extra height in meters and may be negative.[br][br]
## Row 0 is the map's NORTH edge, the last row is the SOUTH edge.[br]
## Column 0 is the map's WEST edge, the last column is the EAST edge.[br][br]
## Used by: [ProceduralTacticsArena]

## The world-space size of one tile (X/Z), in meters.[br]
## This must be identical across every map -- it is hard-baked as ±1.0 local
## offsets into the neighbor-detection raycasts ([code]tile_raycasting.tscn[/code]),
## so changing it here alone would silently break pathfinding/movement.
const TILE_SIZE: float = 1.0
## The world-space height of one grid step (Y), in meters
const HEIGHT_STEP: float = 0.5
## Value used in a grid to mean "no tile here"
const EMPTY: int = -1

## Folder containing one JSON file per map, named "{x}_{y}.json"
const MAPS_DIR: String = "res://data/models/world/exploration/maps/"

## In-memory cache of parsed map files, keyed by [Vector2i] coordinates, so a
## map already loaded this session isn't re-read/re-parsed from disk every time.
static var _cache: Dictionary = {}


## Returns the full parsed map data for the given coordinates (the whole JSON
## document as a [Dictionary]: [code]coords[/code], [code]rows[/code],
## [code]cols[/code], [code]terrain[/code], [code]mobs[/code],
## [code]combat_spawns[/code]), or [code]null[/code] if no map file exists for
## those coordinates.
## [param map_coords] The (x, y) map coordinates
## [returns] The parsed map [Dictionary], or null
static func get_map_data(map_coords: Vector2i) -> Variant:
	if _cache.has(map_coords):
		return _cache[map_coords]
	
	var path: String = "%s%d_%d.json" % [MAPS_DIR, map_coords.x, map_coords.y]
	if not FileAccess.file_exists(path):
		return null
	
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if not file:
		push_error("ExplorationMapLayouts: failed to open map file '%s'" % path)
		return null
	
	var text: String = file.get_as_text()
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		push_error("ExplorationMapLayouts: invalid JSON in map file '%s'" % path)
		return null
	
	_cache[map_coords] = parsed
	return parsed


## Returns whether a playable exploration map exists at [param map_coords]
## (a [code]{x}_{y}.json[/code] under [constant MAPS_DIR]).
static func map_exists(map_coords: Vector2i) -> bool:
	return FileAccess.file_exists("%s%d_%d.json" % [MAPS_DIR, map_coords.x, map_coords.y])


const ACT1_PATH: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]


static func map_reachable(map_coords: Vector2i, world_unlocked: bool) -> bool:
	if not map_exists(map_coords):
		return false
	if world_unlocked:
		return true
	return ACT1_PATH.has(map_coords)


## Returns the height-grid (2D array of ints) for the given map coordinates,
## or [code]null[/code] if none is defined.
## [param map_coords] The (x, y) map coordinates
## [returns] The 2D grid (Array of Array of int), or null
static func get_grid(map_coords: Vector2i) -> Variant:
	var data: Variant = get_map_data(map_coords)
	if data == null:
		return null
	return data.get("terrain")


static func get_half_extent(map_coords: Vector2i) -> Vector2:
	var data: Variant = get_map_data(map_coords)
	if data == null:
		return Vector2.ZERO
	var rows: int = int(data.get("rows", 0))
	var cols: int = int(data.get("cols", 0))
	if rows <= 0 or cols <= 0:
		return Vector2.ZERO
	return Vector2(
		(cols - 1) * TILE_SIZE / 2.0,
		(rows - 1) * TILE_SIZE / 2.0
	)


static func neighbor_origin_offset(from_coords: Vector2i, to_coords: Vector2i) -> Vector3:
	var delta: Vector2i = to_coords - from_coords
	var from_half: Vector2 = get_half_extent(from_coords)
	var to_half: Vector2 = get_half_extent(to_coords)
	var ox: float = 0.0
	var oz: float = 0.0
	if delta.x != 0:
		ox = float(delta.x) * (from_half.x + TILE_SIZE + to_half.x)
	if delta.y != 0:
		oz = float(delta.y) * (from_half.y + TILE_SIZE + to_half.y)
	return Vector3(ox, 0.0, oz)


static var _map_coords_cache: Array[Vector2i] = []
static var _origin_maps: Dictionary = {}


static func list_map_coords() -> Array[Vector2i]:
	if not _map_coords_cache.is_empty():
		return _map_coords_cache
	var out: Array[Vector2i] = []
	var dir: DirAccess = DirAccess.open(MAPS_DIR)
	if dir == null:
		return out
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var stem: String = file_name.get_basename()
			var parts: PackedStringArray = stem.split("_")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				out.append(Vector2i(parts[0].to_int(), parts[1].to_int()))
		file_name = dir.get_next()
	dir.list_dir_end()
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	_map_coords_cache = out
	return out


static func world_origin_offset(from_coords: Vector2i, to_coords: Vector2i) -> Vector3:
	if from_coords == to_coords:
		return Vector3.ZERO
	if not _origin_maps.has(from_coords):
		_origin_maps[from_coords] = _build_origin_map(from_coords)
	var origins: Dictionary = _origin_maps[from_coords]
	if origins.has(to_coords):
		return origins[to_coords] as Vector3
	return neighbor_origin_offset(from_coords, to_coords)


static func _build_origin_map(from_coords: Vector2i) -> Dictionary:
	var origins: Dictionary = {from_coords: Vector3.ZERO}
	var queue: Array[Vector2i] = [from_coords]
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	]
	while not queue.is_empty():
		var curr: Vector2i = queue.pop_front()
		var curr_origin: Vector3 = origins[curr]
		for dir: Vector2i in dirs:
			var next: Vector2i = curr + dir
			if origins.has(next) or get_map_data(next) == null:
				continue
			origins[next] = curr_origin + neighbor_origin_offset(curr, next)
			queue.append(next)
	return origins


static func get_level_range(map_coords: Vector2i) -> Vector2i:
	var data: Variant = get_map_data(map_coords)
	if data == null or not (data is Dictionary):
		return Vector2i(MobLevel.DEFAULT_MIN, MobLevel.DEFAULT_MAX)
	return MobLevel.normalize_range(
		int(data.get("level_min", MobLevel.DEFAULT_MIN)),
		int(data.get("level_max", MobLevel.DEFAULT_MAX))
	)


static func first_decoration_cell(map_coords: Vector2i, model: String) -> Vector2i:
	var data: Variant = get_map_data(map_coords)
	if data == null or not (data is Dictionary):
		return Vector2i(-1, -1)
	var decorations: Variant = data.get("decorations", [])
	if decorations is Array:
		for entry: Variant in decorations:
			if entry is Dictionary and str(entry.get("model", "")) == model:
				return Vector2i(int(entry.get("row", -1)), int(entry.get("col", -1)))
	return Vector2i(-1, -1)


static func first_walkable_neighbor(map_coords: Vector2i, cell: Vector2i) -> Vector2i:
	var offsets: Array[Vector2i] = [
		Vector2i(0, 1),
		Vector2i(0, -1),
		Vector2i(1, 0),
		Vector2i(-1, 0),
	]
	for offset: Vector2i in offsets:
		var neighbor: Vector2i = cell + offset
		if is_cell_walkable(map_coords, neighbor):
			return neighbor
	return Vector2i(-1, -1)


static func is_cell_walkable(map_coords: Vector2i, cell: Vector2i) -> bool:
	var data: Variant = get_map_data(map_coords)
	if data == null or not (data is Dictionary):
		return false
	var grid: Variant = data.get("terrain")
	if not (grid is Array) or cell.x < 0 or cell.x >= grid.size():
		return false
	var row: Variant = grid[cell.x]
	if not (row is Array) or cell.y < 0 or cell.y >= row.size():
		return false
	var gap_cells: Dictionary = {}
	var gaps: Variant = data.get("gaps", [])
	if gaps is Array:
		for entry: Variant in gaps:
			if entry is Dictionary:
				gap_cells[Vector2i(int(entry.get("row", -1)), int(entry.get("col", -1)))] = true
	if gap_cells.has(cell):
		return false
	if int(row[cell.y]) != EMPTY:
		return true
	var walkways: Variant = data.get("walkways", [])
	if walkways is Array:
		for entry: Variant in walkways:
			if entry is Dictionary and int(entry.get("row", -1)) == cell.x and int(entry.get("col", -1)) == cell.y:
				return true
	return false
