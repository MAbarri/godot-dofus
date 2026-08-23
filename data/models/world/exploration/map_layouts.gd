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
##   "rows": 10,
##   "cols": 10,
##   "terrain": [[0, 0, ...], ...],
##   "mobs": [],
##   "combat_spawns": { "player": [], "enemy": [] },
##   "decorations": [],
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
## Optional [code]npcs[/code] array: [code]{ "row", "col", "id", "name", "info",
## "sprite", "dialogue": ["page 1", ...], "stationary": false, "starts_combat": false,
## "combat_roster": ["general", ...] }[/code]. Clicking the NPC in exploration
## opens their conversation. [code]stationary[/code] keeps them on their tile instead of wandering.
## Dialogue pages may use [code]"Speaker :: line"[/code] to change the title per page.
## [code]starts_combat[/code] plus [code]combat_roster[/code] starts a fight on this map after the last page.[br]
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
