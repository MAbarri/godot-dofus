class_name ProceduralTacticsArena
extends TacticsArena
## Generates its own tiles at runtime from a plain height-grid (see [ExplorationMapLayouts]),
## instead of relying on a Blender-exported mesh.[br]
## Everything else -- tile conversion, pathfinding, hover markers -- is inherited
## unchanged from [TacticsArena]; this class only adds the tile generation step.
##
## Each grid cell gets two meshes: a "Tile" plane (the same invisible-until-highlighted
## overlay [TacticsTile] already manages for combat) and a "Floor" box sitting just below
## it, which is always visible -- this is what gives exploration mode a visible ground,
## the same way the Blender-authored "Terrain" mesh does for combat maps.
##
## Used by: [ExplorationLevel]

## Which map's layout to generate -- looked up via [method ExplorationMapLayouts.get_map_data],
## which reads it from [code]res://data/models/world/exploration/maps/{x}_{y}.json[/code].[br]
## Set at runtime on the shared exploration/combat templates before the arena enters the tree.
@export var map_coords: Vector2i = Vector2i.ZERO

## Whether to show mobs' visible markers (see [method _attach_mob_markers]).[br]
## True for exploration (mobs should be seen before you walk into them), false for combat
## (see [code]combat_level_template.tscn[/code]) -- a fight only shows its own participants,
## not the other mobs still roaming the same map's terrain.
@export var show_mob_markers: bool = true
@export var show_combat_grid: bool = false
@export_group("Distant Landscape")
@export var distant_landscape_enabled: bool = true:
	set(value):
		distant_landscape_enabled = value
		_rebuild_distant_landscape()
@export var distant_landscape_include_neighbors: bool = true:
	set(value):
		distant_landscape_include_neighbors = value
		_rebuild_distant_landscape()
@export_range(0.0, 400.0, 1.0) var distant_landscape_extent: float = 150.0:
	set(value):
		distant_landscape_extent = value
		_rebuild_distant_landscape()
@export_range(0.0, 8.0, 0.1) var distant_landscape_surface_height: float = 0.1:
	set(value):
		distant_landscape_surface_height = value
		_rebuild_distant_landscape()
@export_range(-2.0, 24.0, 0.1) var distant_landscape_hole_margin: float = -0.3:
	set(value):
		distant_landscape_hole_margin = value
		_rebuild_distant_landscape()
@export_range(1.0, 40.0, 0.5) var distant_landscape_skirt_end: float = 7.5:
	set(value):
		distant_landscape_skirt_end = value
		_rebuild_distant_landscape()
@export_range(0.0, 60.0, 0.5) var distant_landscape_hills_start: float = 1.0:
	set(value):
		distant_landscape_hills_start = value
		_rebuild_distant_landscape()
@export_range(5.0, 100.0, 0.5) var distant_landscape_hills_end: float = 28.0:
	set(value):
		distant_landscape_hills_end = value
		_rebuild_distant_landscape()
@export_range(5.0, 120.0, 0.5) var distant_landscape_peaks_start: float = 44.0:
	set(value):
		distant_landscape_peaks_start = value
		_rebuild_distant_landscape()
@export_range(10.0, 160.0, 0.5) var distant_landscape_peaks_end: float = 134.5:
	set(value):
		distant_landscape_peaks_end = value
		_rebuild_distant_landscape()
@export_range(0.0, 6.0, 0.05) var distant_landscape_skirt_height: float = 2.2:
	set(value):
		distant_landscape_skirt_height = value
		_rebuild_distant_landscape()
@export_range(0.0, 24.0, 0.1) var distant_landscape_hills_height: float = 7.5:
	set(value):
		distant_landscape_hills_height = value
		_rebuild_distant_landscape()
@export_range(0.0, 80.0, 0.1) var distant_landscape_peaks_height: float = 36.0:
	set(value):
		distant_landscape_peaks_height = value
		_rebuild_distant_landscape()
@export var distant_landscape_grass_color: Color = Color(0.2392, 0.4059, 0.5529):
	set(value):
		distant_landscape_grass_color = value
		_rebuild_distant_landscape()
@export var distant_landscape_grass_tip_color: Color = Color(0.0681, 0.4578, 0.4968):
	set(value):
		distant_landscape_grass_tip_color = value
		_rebuild_distant_landscape()
@export var distant_landscape_rock_color: Color = Color(0.46, 0.40, 0.34):
	set(value):
		distant_landscape_rock_color = value
		_rebuild_distant_landscape()
@export var distant_landscape_snow_color: Color = Color(0.84, 0.87, 0.90):
	set(value):
		distant_landscape_snow_color = value
		_rebuild_distant_landscape()
@export var map_placeholder_color: Color = Color(0.0965, 0.2109, 0.0531):
	set(value):
		map_placeholder_color = value
		_apply_map_placeholder_color()
var wanderers: Array[ExplorationWanderer] = []
var mob_encounter_service: MobEncounterService = null
var encounter_world_time: float = 0.0
var _walkway_lookup: Dictionary = {}
var _distant_landscape_ready: bool = false
var _suppress_landscape_rebuild: bool = false

## Folders containing the grid-aligned decoration models a map's [code]decorations[/code]
## data can reference by name (e.g. [code]{"model": "wall", "pack": "mini_arena"}[/code] ->
## this dictionary's "mini_arena" folder's [code]wall.glb[/code]).[br]
## A decoration entry with no [code]pack[/code] field defaults to "mini_arena" (see
## [method _resolve_decoration_model_path]), so maps authored before this dictionary grew
## extra packs keep working unchanged.
const DECORATION_PACK_DIRS: Dictionary = {
	"mini_arena": "res://assets/models/kenney_mini_arena/",
	"nature_kit": "res://assets/models/kenney_nature_kit/",
	"mini_dungeon": "res://assets/models/kenney_mini_dungeon/",
	"modular_dungeon": "res://assets/models/kenney_modular_dungeon/",
	"modular_cave": "res://assets/models/kenney_modular_cave/",
	"graveyard": "res://assets/models/kenney_graveyard/",
	"pirate": "res://assets/models/kenney_pirate/",
	"kaykit_dungeon": "res://assets/models/kaykit_dungeon/",
	"fantasy_rts": "res://assets/models/quaternius_fantasy_rts/",
}
## Which pack a decoration entry belongs to when its data has no explicit [code]pack[/code] field.
const DEFAULT_DECORATION_PACK: String = "mini_arena"

## Thickness of the always-visible floor block under each tile, in meters.
## This is only the cap thickness for level-0 tiles; higher tiles extend further
## down as full columns to avoid side gaps (see [method _make_floor_mesh]).
const FLOOR_THICKNESS: float = 0.1
const NATURE_KIT_PIVOT_Y: float = 0.05
const FLOOR_STACK_STEP: float = 0.003
## Y position of the common baseline all tile columns extend down to.
## Kept well above the ground plane so their bottom faces never coplanar with it.
const FLOOR_BASELINE: float = -0.1
## Ground color per height level -- darker at low elevation, lighter higher up.
## Levels beyond the last entry reuse the last color.
const FLOOR_COLORS: Array[Color] = [
	Color(0.30, 0.52, 0.46),
	Color(0.42, 0.65, 0.59),
	Color(0.54, 0.73, 0.68),
	Color(0.65, 0.80, 0.75),
]

const TERRAIN_MATERIAL_PATH: String = "res://data/models/world/terrain/terrain_mat.tres"
const TERRAIN_TILE_EXTENT: Vector2 = Vector2(0.505, 0.505)
const TERRAIN_WALKWAY_EXTENT: Vector2 = Vector2(0.46, 0.46)
const PATH_COLOR: Color = Color(0.64, 0.49, 0.31, 1.0)

const NEIGHBOR_FAR_DISTANCE: int = 2
const NEIGHBOR_FAR_VISIBILITY_END: float = 72.0
const NEIGHBOR_FAR_VISIBILITY_FADE: float = 16.0

static var _outline_material: ShaderMaterial = null
static var _neighbor_haze_material: StandardMaterial3D = null
static var _neighbor_sprite_frost_shader: Shader = null
static var _water_material: ShaderMaterial = null
static var _cloud_layer_material: ShaderMaterial = null
static var _terrain_material: ShaderMaterial = null
static var _floor_materials: Dictionary = {}
static var _combat_grid_material: ShaderMaterial = null
static var _chunk_floor_meshes: Dictionary = {}
static var _chunk_water_mesh: PlaneMesh = null
static var _chunk_walkway_mesh: PlaneMesh = null
static var _map_placeholder_material: StandardMaterial3D = null


func _ready() -> void:
	_generate_tiles() # Build this map's tiles before the parent sets up the arena service
	super._ready()


## Configures tiles (inherited: converts MeshInstance3D -> StaticBody3D/[TacticsTile]),
## then attaches the always-visible floor meshes and any mob markers. Both must happen
## AFTER conversion, since [TacticsTileService] relies on each MeshInstance3D's first
## child being the collision body it creates -- adding children before that would break it.
func configure_tiles() -> void:
	super.configure_tiles()
	_attach_floor_meshes()
	_attach_combat_grid()
	_attach_mob_markers()
	_attach_npc_markers()
	_add_arena_ground_plane()
	_distant_landscape_ready = true
	_add_distant_landscape()
	_add_cloud_layer()


## Builds one flat [MeshInstance3D] per grid cell into $Tiles, using the height-grid
## registered for [member map_coords] in [ExplorationMapLayouts].[br]
## Marks the grid's center cell as "spawn_default" on every map -- this is the tile used
## whenever a map is loaded "directly" rather than via a border transition: the initial
## exploration entry point, AND (since Phase 3) returning here after winning a fight
## triggered on this map. Every map needs this tile, not just (0, 0).[br]
## Also tags tiles listed in the map's [code]combat_spawns[/code] data with
## "spawn_player_N" / "spawn_enemy_N" groups (N = slot index 0-7), so combat can find its
## fixed 8-a-side spawn tiles the same way exploration finds "spawn_default" -- see
## [CombatSpawnService].[br]
## Also tags tiles listed in the map's [code]mobs[/code] data with a "mob_tile" group plus
## metadata (mob id + enemy roster), so [ExplorationLevel] can detect the leader walking
## onto one and trigger combat -- see [method _attach_mob_markers].[br]
## Also places grid-snapped decorations from the map's [code]decorations[/code] data (see
## [method _place_decorations_for_cell]) -- on ANY cell, gap or walkable. A gap with no
## [code]walkways[/code] entry has no TacticsTile (obstacle). A gap listed in [code]walkways[/code]
## still generates a tile for pathfinding but skips the solid floor column so water/holes show.
func _generate_tiles() -> void:
	var map_data: Variant = ExplorationMapLayouts.get_map_data(map_coords)
	if map_data == null:
		push_error("ProceduralTacticsArena: no layout registered for map_coords %s" % map_coords)
		return
	
	var grid: Array = map_data.get("terrain")
	var spawn_groups_by_cell: Dictionary = _build_spawn_groups_by_cell(map_data.get("combat_spawns"))
	var mobs_raw: Variant = map_data.get("mobs")
	if mob_encounter_service != null and map_data is Dictionary:
		mobs_raw = mob_encounter_service.get_active_mobs(map_coords, map_data as Dictionary, encounter_world_time)
	var mob_data_by_cell: Dictionary = _build_mob_data_by_cell(mobs_raw)
	var npc_data_by_cell: Dictionary = _build_npc_data_by_cell(map_data.get("npcs"))
	var decoration_data_by_cell: Dictionary = _build_decoration_data_by_cell(map_data.get("decorations"))
	var ramp_data_by_cell: Dictionary = _build_ramp_data_by_cell(map_data.get("ramps"))
	var walkway_data_by_cell: Dictionary = _build_walkway_data_by_cell(map_data.get("walkways"))
	_walkway_lookup = walkway_data_by_cell
	var gap_cells: Dictionary = _build_gap_cells(map_data.get("gaps"))
	var blocked_by_cell: Dictionary = _build_blocked_edges_by_cell(map_data.get("blocked_edges"))
	
	var tiles_node: Node3D = $Tiles
	var decorations_node: Node3D = Node3D.new()
	decorations_node.name = "Decorations"
	add_child(decorations_node)
	
	var rows: int = grid.size()
	var cols: int = grid[0].size()
	var half_width: float = (cols - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	var half_depth: float = (rows - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	
	for row: int in range(rows):
		for col: int in range(cols):
			var level: int = grid[row][col]
			var cell: Vector2i = Vector2i(row, col)
			var world_x: float = col * ExplorationMapLayouts.TILE_SIZE - half_width
			var world_z: float = row * ExplorationMapLayouts.TILE_SIZE - half_depth
			
			var ramp: Variant = ramp_data_by_cell.get(cell)
			var walkway: Variant = walkway_data_by_cell.get(cell)
			var is_gap: bool = level == ExplorationMapLayouts.EMPTY or gap_cells.has(cell)
			if is_gap and not (ramp is Dictionary) and not (walkway is Dictionary):
				if decoration_data_by_cell.has(cell):
					_place_cell_decorations(decorations_node, decoration_data_by_cell[cell], world_x, _cell_surface_y(level, null), world_z, null, false, cell)
				continue
			var surface_y: float = _cell_surface_y(level, ramp, walkway)
			
			var mesh_instance: MeshInstance3D = MeshInstance3D.new()
			mesh_instance.name = "Tile_%d_%d" % [row, col]
			mesh_instance.visible = false
			
			if ramp is Dictionary:
				mesh_instance.mesh = _make_ramp_plane_mesh(ramp)
				mesh_instance.set_meta("is_ramp", true)
				mesh_instance.set_meta("ramp_from", int(ramp.get("from", 0)))
				mesh_instance.set_meta("ramp_to", int(ramp.get("to", 0)))
				mesh_instance.set_meta("ramp_dir", str(ramp.get("dir", "east")))
			else:
				if walkway is Dictionary:
					mesh_instance.set_meta("is_walkway", true)
				var plane: PlaneMesh = PlaneMesh.new()
				plane.size = Vector2.ONE * ExplorationMapLayouts.TILE_SIZE * 1.01
				mesh_instance.mesh = plane
			
			mesh_instance.position = Vector3(world_x, surface_y, world_z)
			mesh_instance.set_meta("map_cell", cell)
			if blocked_by_cell.has(cell):
				mesh_instance.set_meta("blocked_edges", blocked_by_cell[cell])
			
			if row == rows / 2 and col == cols / 2:
				mesh_instance.add_to_group("spawn_default")
			
			if spawn_groups_by_cell.has(cell):
				for group_name: String in spawn_groups_by_cell[cell]:
					mesh_instance.add_to_group(group_name)
			
			if mob_data_by_cell.has(cell):
				var mob: Dictionary = mob_data_by_cell[cell]
				mesh_instance.add_to_group("mob_tile")
				mesh_instance.set_meta("mob_id", mob.get("id", ""))
				mesh_instance.set_meta("mob_roster", mob.get("roster", []))

			if npc_data_by_cell.has(cell):
				mesh_instance.add_to_group("npc_tile")
				mesh_instance.set_meta("npc_data", npc_data_by_cell[cell])
			
			if decoration_data_by_cell.has(cell):
				var entries: Array = decoration_data_by_cell[cell]
				if not (ramp is Dictionary):
					for entry: Dictionary in entries:
						if entry.get("layer", "prop") == "floor" and not _is_water_decoration(entry):
							mesh_instance.set_meta("has_custom_floor", true)
							break
				_place_cell_decorations(decorations_node, entries, world_x, _cell_surface_y(level, ramp), world_z, ramp, false, cell)
			
			tiles_node.add_child(mesh_instance)
	_place_tile_lights(self, map_data, half_width, half_depth, ramp_data_by_cell, walkway_data_by_cell, grid)
	_ensure_spawn_default(tiles_node)


func _ensure_spawn_default(tiles_node: Node3D) -> void:
	for tile: Node in tiles_node.get_children():
		if tile.is_in_group("spawn_default"):
			return
	var best: Node3D = null
	var best_dist: float = INF
	for tile: Node in tiles_node.get_children():
		if not (tile is Node3D):
			continue
		var node: Node3D = tile as Node3D
		var dist: float = Vector2(node.position.x, node.position.z).length_squared()
		if dist < best_dist:
			best_dist = dist
			best = node
	if best:
		best.add_to_group("spawn_default")


## Builds a lookup of grid cell -> list of Godot group names to tag that cell's tile
## with, from a map's [code]combat_spawns[/code] data (parsed JSON: [code]{"player": [...],
## "enemy": [...]}[/code], each an ordered array of up to 8 [code]{"row": r, "col": c}[/code]
## entries). Slot index (position in the array) becomes the group's "_N" suffix, e.g. the
## first entry in "player" becomes "spawn_player_0".
## [param combat_spawns] The parsed [code]combat_spawns[/code] dictionary, or null/empty
## [returns] Dictionary of [Vector2i] (row, col) -> [code]Array[String][/code] of group names
func _build_spawn_groups_by_cell(combat_spawns: Variant) -> Dictionary:
	var result: Dictionary = {}
	if combat_spawns == null or not (combat_spawns is Dictionary):
		return result
	
	for side: String in ["player", "enemy"]:
		var slots: Variant = combat_spawns.get(side)
		if slots == null or not (slots is Array):
			continue
		for i: int in range(slots.size()):
			var slot: Dictionary = slots[i]
			var cell: Vector2i = Vector2i(int(slot.get("row", -1)), int(slot.get("col", -1)))
			var group_name: String = "spawn_%s_%d" % [side, i]
			if not result.has(cell):
				result[cell] = []
			result[cell].append(group_name)
	
	return result


## Builds a lookup of grid cell -> mob data ([code]{"id": String, "roster": Array[String]}[/code]),
## from a map's [code]mobs[/code] data (parsed JSON: an array of
## [code]{"row": r, "col": c, "id": "mob_0", "roster": ["skeleton", ...]}[/code] entries).
## [param mobs] The parsed [code]mobs[/code] array, or null/empty
## [returns] Dictionary of [Vector2i] (row, col) -> mob data [Dictionary]
func _build_mob_data_by_cell(mobs: Variant) -> Dictionary:
	var result: Dictionary = {}
	if mobs == null or not (mobs is Array):
		return result
	
	for mob: Dictionary in mobs:
		var cell: Vector2i = Vector2i(int(mob.get("row", -1)), int(mob.get("col", -1)))
		result[cell] = mob
	
	return result


func _build_npc_data_by_cell(npcs: Variant) -> Dictionary:
	var result: Dictionary = {}
	if npcs == null or not (npcs is Array):
		return result
	for npc: Dictionary in npcs:
		var cell: Vector2i = Vector2i(int(npc.get("row", -1)), int(npc.get("col", -1)))
		result[cell] = npc
	return result


func _place_tile_lights(parent: Node3D, map_data: Variant, half_w: float, half_d: float, ramp_data_by_cell: Dictionary, walkway_data_by_cell: Dictionary, grid: Array) -> void:
	if map_data == null or not (map_data is Dictionary):
		return
	var lights: Variant = (map_data as Dictionary).get("lights", [])
	if lights == null or not (lights is Array) or (lights as Array).is_empty():
		return
	var rows: int = grid.size()
	if rows == 0:
		return
	var cols: int = (grid[0] as Array).size()
	var root: Node3D = Node3D.new()
	root.name = "TileLights"
	parent.add_child(root)
	for entry_v: Variant in lights:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var row: int = int(entry.get("row", -1))
		var col: int = int(entry.get("col", -1))
		if row < 0 or col < 0 or row >= rows or col >= cols:
			continue
		var cell: Vector2i = Vector2i(row, col)
		var level: int = int(grid[row][col])
		var surface_y: float = _cell_surface_y(level, ramp_data_by_cell.get(cell), walkway_data_by_cell.get(cell))
		var y: float = surface_y + 1.15 + float(entry.get("elevation", 0.0))
		var world_x: float = float(col) * ExplorationMapLayouts.TILE_SIZE - half_w
		var world_z: float = float(row) * ExplorationMapLayouts.TILE_SIZE - half_d
		root.add_child(_make_tile_light(entry, Vector3(world_x, y, world_z)))


func _make_tile_light(entry: Dictionary, pos: Vector3) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	var color: Color = _parse_light_color(entry.get("color", "#ff9e4d"))
	var energy: float = float(entry.get("energy", 3.0))
	light.light_color = color
	light.light_energy = 0.0
	light.set_meta("base_energy", energy)
	light.omni_range = maxf(float(entry.get("range", 7.0)), 0.5)
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.light_specular = 0.35
	light.position = pos
	light.visible = false
	light.add_to_group(DayNightCycle.TILE_LIGHT_GROUP, true)
	return light


func _parse_light_color(value: Variant) -> Color:
	if value is String:
		return Color.from_string(str(value), Color(1.0, 0.62, 0.32))
	if value is Array and (value as Array).size() >= 3:
		var arr: Array = value
		return Color(float(arr[0]), float(arr[1]), float(arr[2]))
	return Color(1.0, 0.62, 0.32)


## Builds a lookup of grid cell -> list of decoration entries, from a map's
## [code]decorations[/code] data (parsed JSON: an array of [code]{"row": r, "col": c,
## "model": "wall", "rotation": 0, "layer": "prop", "pack": "mini_arena"}[/code] entries).[br]
## [code]rotation[/code] is in degrees and should be one of 0/90/180/270 (grid-snapped --
## everything about a decoration's placement is bound to the tile grid, no free rotation).[br]
## [code]pack[/code] is optional, defaults to [constant DEFAULT_DECORATION_PACK] -- selects
## which folder in [member DECORATION_PACK_DIRS] the [code]model[/code] name resolves in.[br]
## [code]layer[/code] is optional, defaults to [code]"prop"[/code]:[br]
## - [code]"prop"[/code]: an additive object placed at/above the tile (or at ground level,
##   for a gap cell) -- walls, statues, trees, etc. Whether it blocks movement is entirely
##   a consequence of the underlying terrain (gap = already unwalkable; normal tile = not).[br]
## - [code]"floor"[/code]: replaces this tile's default colored floor box with this model
##   instead (e.g. "floor-detail", "bricks") -- only meaningful on a normal (non-gap) tile.
## [param decorations] The parsed [code]decorations[/code] array, or null/empty
## [returns] Dictionary of [Vector2i] (row, col) -> [code]Array[Dictionary][/code] of decoration entries
func _build_decoration_data_by_cell(decorations: Variant) -> Dictionary:
	var result: Dictionary = {}
	if decorations == null or not (decorations is Array):
		return result
	
	for entry: Dictionary in decorations:
		var cell: Vector2i = Vector2i(int(entry.get("row", -1)), int(entry.get("col", -1)))
		if not result.has(cell):
			result[cell] = []
		result[cell].append(entry)
	
	return result


func _build_ramp_data_by_cell(ramps: Variant) -> Dictionary:
	var result: Dictionary = {}
	if ramps == null or not (ramps is Array):
		return result
	for entry: Dictionary in ramps:
		var cell: Vector2i = Vector2i(int(entry.get("row", -1)), int(entry.get("col", -1)))
		var dir: String = str(entry.get("dir", ""))
		if dir != "east" and dir != "west" and dir != "north" and dir != "south":
			continue
		var from_h: int = int(entry.get("from", 0))
		var to_h: int = int(entry.get("to", from_h))
		if from_h == to_h or from_h < 0 or to_h < 0:
			continue
		result[cell] = { "dir": dir, "from": from_h, "to": to_h }
	return result


func _build_walkway_data_by_cell(walkways: Variant) -> Dictionary:
	var result: Dictionary = {}
	if walkways == null or not (walkways is Array):
		return result
	for entry: Dictionary in walkways:
		var cell: Vector2i = Vector2i(int(entry.get("row", -1)), int(entry.get("col", -1)))
		if cell.x < 0 or cell.y < 0:
			continue
		result[cell] = { "height": maxf(float(entry.get("height", 0)), 0.0) }
	return result


func _build_gap_cells(gaps: Variant) -> Dictionary:
	var result: Dictionary = {}
	if gaps == null or not (gaps is Array):
		return result
	for entry: Dictionary in gaps:
		var cell: Vector2i = Vector2i(int(entry.get("row", -1)), int(entry.get("col", -1)))
		if cell.x < 0 or cell.y < 0:
			continue
		result[cell] = true
	return result


func _build_blocked_edges_by_cell(edges: Variant) -> Dictionary:
	var result: Dictionary = {}
	if edges == null or not (edges is Array):
		return result
	for entry: Dictionary in edges:
		var cell: Vector2i = Vector2i(int(entry.get("row", -1)), int(entry.get("col", -1)))
		var dir: String = str(entry.get("dir", ""))
		if cell.x < 0 or cell.y < 0:
			continue
		if dir != "north" and dir != "south" and dir != "east" and dir != "west":
			continue
		var dirs: PackedStringArray = result.get(cell, PackedStringArray())
		if not dirs.has(dir):
			dirs.append(dir)
		result[cell] = dirs
	return result


func _cell_surface_y(level: int, ramp: Variant, walkway: Variant = null) -> float:
	if ramp is Dictionary:
		return (int(ramp.get("from", 0)) + int(ramp.get("to", 0))) * ExplorationMapLayouts.HEIGHT_STEP * 0.5
	if walkway is Dictionary:
		return float(walkway.get("height", 0)) * ExplorationMapLayouts.HEIGHT_STEP
	return float(maxi(level, 0)) * ExplorationMapLayouts.HEIGHT_STEP


func _ramp_top_corners(from_h: int, to_h: int, dir: String, mid_y: float) -> PackedVector3Array:
	var hw: float = ExplorationMapLayouts.TILE_SIZE * 0.505
	var from_y: float = float(from_h) * ExplorationMapLayouts.HEIGHT_STEP - mid_y
	var to_y: float = float(to_h) * ExplorationMapLayouts.HEIGHT_STEP - mid_y
	var nw: float = from_y
	var ne: float = from_y
	var se: float = from_y
	var sw: float = from_y
	match dir:
		"east":
			nw = from_y
			sw = from_y
			ne = to_y
			se = to_y
		"west":
			ne = from_y
			se = from_y
			nw = to_y
			sw = to_y
		"south":
			nw = from_y
			ne = from_y
			sw = to_y
			se = to_y
		"north":
			sw = from_y
			se = from_y
			nw = to_y
			ne = to_y
	return PackedVector3Array([
		Vector3(-hw, nw, -hw),
		Vector3(hw, ne, -hw),
		Vector3(hw, se, hw),
		Vector3(-hw, sw, hw),
	])


func _add_mesh_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(b)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(c)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(c)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(d)


func _make_ramp_plane_mesh(ramp: Dictionary) -> ArrayMesh:
	var from_h: int = int(ramp.get("from", 0))
	var to_h: int = int(ramp.get("to", 0))
	var dir: String = str(ramp.get("dir", "east"))
	var mid_y: float = (from_h + to_h) * ExplorationMapLayouts.HEIGHT_STEP * 0.5
	var top: PackedVector3Array = _ramp_top_corners(from_h, to_h, dir, mid_y)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_mesh_quad(st, top[0], top[1], top[2], top[3])
	st.generate_normals()
	return st.commit()


func _make_ramp_floor_mesh(from_h: int, to_h: int, dir: String, mid_y: float, path_edges: Vector4 = Vector4.ZERO) -> MeshInstance3D:
	var hw: float = ExplorationMapLayouts.TILE_SIZE * 0.505
	var bot_y: float = FLOOR_BASELINE - mid_y
	var top: PackedVector3Array = _ramp_top_corners(from_h, to_h, dir, mid_y)
	var bot: PackedVector3Array = PackedVector3Array([
		Vector3(-hw, bot_y, -hw),
		Vector3(hw, bot_y, -hw),
		Vector3(hw, bot_y, hw),
		Vector3(-hw, bot_y, hw),
	])
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_mesh_quad(st, top[0], top[1], top[2], top[3])
	_add_mesh_quad(st, bot[0], bot[3], bot[2], bot[1])
	_add_mesh_quad(st, bot[0], top[0], top[3], bot[3])
	_add_mesh_quad(st, bot[1], bot[2], top[2], top[1])
	_add_mesh_quad(st, bot[0], bot[1], top[1], top[0])
	_add_mesh_quad(st, bot[3], top[3], top[2], bot[2])
	st.generate_normals()
	var floor_instance: MeshInstance3D = MeshInstance3D.new()
	floor_instance.name = "Floor"
	floor_instance.mesh = st.commit()
	_bind_terrain(
		floor_instance,
		FLOOR_COLORS[clampi(from_h, 0, FLOOR_COLORS.size() - 1)],
		0.0,
		path_edges,
		TERRAIN_TILE_EXTENT
	)
	return floor_instance


## Adds a "Floor" mesh as a child of every already-converted [TacticsTile], recovering
## each tile's height level from its own Y position (set in [method _generate_tiles]).[br]
## Skips any tile tagged [code]has_custom_floor[/code] -- [method _generate_tiles] already
## placed a decoration-model floor replacement for it (see [member DECORATION_PACK_DIRS]).
func _attach_floor_meshes() -> void:
	var walkways: Dictionary = {}
	for tile: TacticsTile in $Tiles.get_children():
		if tile.get_meta("is_walkway", false):
			var walk_cell: Variant = tile.get_meta("map_cell", null)
			if walk_cell is Vector2i:
				walkways[walk_cell] = true
	for tile: TacticsTile in $Tiles.get_children():
		if tile.get_meta("has_custom_floor", false):
			continue
		var cell: Variant = tile.get_meta("map_cell", Vector2i(-1, -1))
		var edges: Vector4 = _path_edges_for_cell(cell, walkways)
		if tile.get_meta("is_walkway", false):
			tile.add_child(_make_walkway_mesh())
			continue
		if tile.get_meta("is_ramp", false):
			tile.add_child(_make_ramp_floor_mesh(
				int(tile.get_meta("ramp_from", 0)),
				int(tile.get_meta("ramp_to", 0)),
				str(tile.get_meta("ramp_dir", "east")),
				tile.position.y,
				edges
			))
			continue
		var level: int = roundi(tile.position.y / ExplorationMapLayouts.HEIGHT_STEP)
		tile.add_child(_make_floor_mesh(level, edges))


func _attach_combat_grid() -> void:
	if not show_combat_grid:
		return
	var mat: ShaderMaterial = _shared_combat_grid_material()
	for tile: TacticsTile in $Tiles.get_children():
		var src: MeshInstance3D = tile.get_node_or_null("Tile") as MeshInstance3D
		if src == null or src.mesh == null:
			continue
		var grid: MeshInstance3D = MeshInstance3D.new()
		grid.name = "CombatGrid"
		grid.mesh = src.mesh
		grid.material_override = mat
		grid.position = Vector3(0.0, 0.006, 0.0)
		grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.add_child(grid)


func _shared_combat_grid_material() -> ShaderMaterial:
	if _combat_grid_material:
		return _combat_grid_material
	_combat_grid_material = ShaderMaterial.new()
	_combat_grid_material.shader = load("res://data/shaders/combat_grid.gdshader")
	_combat_grid_material.render_priority = -2
	_combat_grid_material.set_shader_parameter("line_color", Color(0.07, 0.06, 0.05, 0.72))
	_combat_grid_material.set_shader_parameter("line_width", 0.02)
	return _combat_grid_material


## Builds the always-visible ground block for a tile, colored by its height level.[br]
## The box extends from the tile surface all the way down to [constant FLOOR_BASELINE],
## making each tile a solid column -- this closes any visible side gaps between
## adjacent tiles at different height levels (which a thin cap would leave open).[br]
## Sits just below the tile's own position so it doesn't z-fight with the hover/reachable
## overlay [TacticsTile] draws on the "Tile" mesh.
## [param level] The grid height level of the tile this floor belongs to
## [returns] A MeshInstance3D named "Floor" (deliberately NOT "Tile", so [TacticsTile]
## never manages its visibility)
func _make_floor_mesh(level: int, path_edges: Vector4 = Vector4.ZERO) -> MeshInstance3D:
	var floor_instance: MeshInstance3D = MeshInstance3D.new()
	floor_instance.name = "Floor"
	var tile_surface_y: float = level * ExplorationMapLayouts.HEIGHT_STEP
	var col_height: float = tile_surface_y - FLOOR_BASELINE
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(
		ExplorationMapLayouts.TILE_SIZE * 1.01,
		col_height,
		ExplorationMapLayouts.TILE_SIZE * 1.01,
	)
	floor_instance.mesh = box
	floor_instance.position = Vector3(0, -col_height / 2.0, 0)
	_bind_terrain(
		floor_instance,
		FLOOR_COLORS[clampi(level, 0, FLOOR_COLORS.size() - 1)],
		0.0,
		path_edges,
		TERRAIN_TILE_EXTENT
	)
	return floor_instance


func _shared_terrain_material() -> ShaderMaterial:
	if _terrain_material:
		return _terrain_material
	_terrain_material = load(TERRAIN_MATERIAL_PATH) as ShaderMaterial
	if _terrain_material == null:
		_terrain_material = ShaderMaterial.new()
		_terrain_material.shader = load("res://data/shaders/terrain.gdshader")
	return _terrain_material


func _shared_floor_color_material(grass: Color) -> StandardMaterial3D:
	var key: String = str(grass)
	var material: StandardMaterial3D = _floor_materials.get(key) as StandardMaterial3D
	if material:
		return material
	material = StandardMaterial3D.new()
	material.albedo_color = grass
	material.roughness = 0.9
	_floor_materials[key] = material
	return material


func _bind_terrain(mesh_instance: GeometryInstance3D, grass: Color, path_amount: float, path_edges: Vector4, extent: Vector2) -> void:
	mesh_instance.material_override = _shared_floor_color_material(grass)
	_bind_terrain_overlay(mesh_instance, path_amount, path_edges, extent)


func _bind_terrain_overlay(mesh_instance: GeometryInstance3D, path_amount: float, path_edges: Vector4, extent: Vector2) -> void:
	mesh_instance.material_overlay = _shared_terrain_material()
	mesh_instance.set_instance_shader_parameter("path_amount", path_amount)
	mesh_instance.set_instance_shader_parameter("path_edges", path_edges)
	mesh_instance.set_instance_shader_parameter("tile_extent", extent)


func _apply_terrain_overlay_tree(node: Node, path_amount: float, path_edges: Vector4, extent: Vector2) -> void:
	if node is MeshInstance3D:
		_bind_terrain_overlay(node as MeshInstance3D, path_amount, path_edges, extent)
	for child: Node in node.get_children():
		_apply_terrain_overlay_tree(child, path_amount, path_edges, extent)


func _path_edges_for_cell(cell: Variant, walkways: Dictionary) -> Vector4:
	if not (cell is Vector2i):
		return Vector4.ZERO
	var c: Vector2i = cell
	return Vector4(
		1.0 if walkways.has(Vector2i(c.x, c.y + 1)) else 0.0,
		1.0 if walkways.has(Vector2i(c.x, c.y - 1)) else 0.0,
		1.0 if walkways.has(Vector2i(c.x + 1, c.y)) else 0.0,
		1.0 if walkways.has(Vector2i(c.x - 1, c.y)) else 0.0
	)


func _make_walkway_mesh() -> MeshInstance3D:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = "Walkway"
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE * ExplorationMapLayouts.TILE_SIZE * 0.92
	mesh_instance.mesh = plane
	_bind_terrain(mesh_instance, PATH_COLOR, 1.0, Vector4.ZERO, TERRAIN_WALKWAY_EXTENT)
	mesh_instance.position = Vector3(0.0, 0.002, 0.0)
	return mesh_instance


func _attach_mob_markers() -> void:
	if not show_mob_markers:
		return
	var root: Node3D = _get_or_make_wanderers_root()
	for tile: TacticsTile in $Tiles.get_children():
		if not tile.is_in_group("mob_tile"):
			continue
		var roster: Array = tile.get_meta("mob_roster", [])
		if roster.is_empty():
			continue
		var first_id: String = MobEncounterService.roster_entry_id(roster[0])
		if first_id == "":
			continue
		var stats_path: String = "res://data/models/world/stats/mob/%s.tres" % first_id
		if not ResourceLoader.exists(stats_path):
			push_error("ProceduralTacticsArena: unknown enemy type id '%s' in mob roster" % first_id)
			continue
		var stats: StatsResource = load(stats_path)
		var wanderer: ExplorationWanderer = ExplorationWanderer.new()
		root.add_child(wanderer)
		wanderer.setup_mob(tile, stats.sprite, roster, str(tile.get_meta("mob_id", "")))
		wanderers.append(wanderer)


func _attach_npc_markers() -> void:
	if not show_mob_markers:
		return
	var root: Node3D = _get_or_make_wanderers_root()
	for tile: TacticsTile in $Tiles.get_children():
		if not tile.is_in_group("npc_tile"):
			continue
		var data: Dictionary = tile.get_meta("npc_data", {})
		var sprite_path: String = str(data.get("sprite", ""))
		if sprite_path == "" or not ResourceLoader.exists(sprite_path):
			push_error("ProceduralTacticsArena: NPC '%s' is missing a valid sprite" % data.get("id", "?"))
			continue
		var wanderer: ExplorationWanderer = ExplorationWanderer.new()
		root.add_child(wanderer)
		wanderer.setup_npc(tile, sprite_path, data)
		wanderers.append(wanderer)


func get_wanderer_on_tile(tile: TacticsTile) -> ExplorationWanderer:
	if not tile:
		return null
	for wanderer: ExplorationWanderer in wanderers:
		if wanderer.is_on_tile(tile):
			return wanderer
	return null


func _get_or_make_wanderers_root() -> Node3D:
	var existing: Node = get_node_or_null("Wanderers")
	if existing:
		return existing as Node3D
	var root: Node3D = Node3D.new()
	root.name = "Wanderers"
	add_child(root)
	return root


static func get_shared_outline_material() -> ShaderMaterial:
	if _outline_material:
		return _outline_material
	_outline_material = ShaderMaterial.new()
	_outline_material.shader = load("res://data/shaders/outline.gdshader")
	_outline_material.set_shader_parameter("outline_width", 0.0)
	_outline_material.set_shader_parameter("outline_color", Color(0.0, 0.0, 0.0, 1.0))
	_outline_material.set_shader_parameter("outline_enabled", 0.0)
	return _outline_material


func _get_outline_material() -> ShaderMaterial:
	return get_shared_outline_material()


## Recursively walks [param node] and sets the outline shader as [code]next_pass[/code]
## on every [MeshInstance3D] surface found. Safe to call on any GLB instance root —
## handles both surface-override materials and mesh-baked materials.
## Skips surfaces that already have a next_pass set.
func _apply_outline(_node: Node) -> void:
	return


## Instantiates one grid-snapped decoration model per entry in [param entries], parented
## under [param parent_node] (the arena's dedicated "Decorations" node -- see
## [method _generate_tiles]), at the given world position. Rotation is grid-snapped
## (degrees around Y only); there is no free scale -- every decoration is placed at its
## model's native size (see [member DECORATION_PACK_DIRS] for why that's fine even for
## non-grid-uniform packs like "nature_kit").
## [param parent_node] The "Decorations" [Node3D] to add the instantiated model(s) under
## [param entries] One or more decoration entries (each: model/rotation/layer/pack) sharing [param world_position]
## [param world_position] The exact world position to place each entry's model at
func _place_decorations_for_cell(parent_node: Node3D, entries: Array, world_position: Vector3, ramp: Variant = null, apply_outline: bool = true, cell: Vector2i = Vector2i(-1, -1)) -> void:
	for entry: Dictionary in entries:
		var instance: Node3D
		if _is_water_decoration(entry):
			instance = _make_water_mesh()
		else:
			var model_path: String = _resolve_decoration_model_path(entry)
			if not ResourceLoader.exists(model_path):
				push_error("ProceduralTacticsArena: unknown decoration model '%s' in pack '%s' (looked for %s)" % [entry.get("model", ""), entry.get("pack", DEFAULT_DECORATION_PACK), model_path])
				continue
			instance = load(model_path).instantiate()

		instance.position = world_position
		var base_rot: float = deg_to_rad(float(entry.get("rotation", 0)))
		var user_scale: float = float(entry.get("scale", 0.0))
		if user_scale <= 0.0:
			user_scale = 1.0
		if entry.get("pack", DEFAULT_DECORATION_PACK) == "nature_kit" and not _is_water_decoration(entry):
			_flatten_nature_kit_pivot(instance)
		if _decoration_follows_ramp(entry, ramp):
			_align_decoration_to_ramp(instance, ramp, base_rot, user_scale)
		else:
			instance.rotation.y = base_rot
			instance.scale = Vector3.ONE * user_scale

		parent_node.add_child(instance)
		if _decoration_uses_terrain_overlay(entry):
			_apply_terrain_overlay_tree(instance, 0.0, _path_edges_for_cell(cell, _walkway_lookup), TERRAIN_TILE_EXTENT)


func _is_water_decoration(entry: Dictionary) -> bool:
	return str(entry.get("model", "")) == "water"


func _decoration_uses_terrain_overlay(entry: Dictionary) -> bool:
	if _is_water_decoration(entry):
		return false
	if entry.get("layer", "prop") == "floor":
		return true
	return entry.get("pack", DEFAULT_DECORATION_PACK) == "nature_kit"


func _place_cell_decorations(parent_node: Node3D, entries: Array, world_x: float, surface_y: float, world_z: float, ramp: Variant = null, apply_outline: bool = true, cell: Vector2i = Vector2i(-1, -1)) -> void:
	for i: int in range(entries.size()):
		var entry: Dictionary = entries[i]
		var y: float = _decoration_y(entry, surface_y, ramp) + _floor_stack_lift(entry, entries, i)
		var nudge_e: float = clampf(float(entry.get("nudge_e", 0.0)), -0.45, 0.45)
		var nudge_n: float = clampf(float(entry.get("nudge_n", 0.0)), -0.45, 0.45)
		_place_decorations_for_cell(parent_node, [entry], Vector3(world_x + nudge_e, y, world_z - nudge_n), ramp, apply_outline, cell)


func _floor_stack_lift(entry: Dictionary, cell_entries: Array, index: int) -> float:
	if entry.get("layer", "prop") != "floor" or _is_water_decoration(entry):
		return 0.0
	var n: int = 0
	for i: int in range(index):
		var other: Dictionary = cell_entries[i]
		if other.get("layer", "prop") == "floor" and not _is_water_decoration(other):
			n += 1
	return float(n) * FLOOR_STACK_STEP


func _flatten_nature_kit_pivot(instance: Node3D) -> void:
	for child: Node in instance.get_children():
		if child is Node3D:
			var node: Node3D = child
			node.position = node.position + Vector3(0.0, NATURE_KIT_PIVOT_Y, 0.0)


func _decoration_follows_ramp(entry: Dictionary, ramp: Variant) -> bool:
	if not (ramp is Dictionary):
		return false
	return _is_water_decoration(entry) or entry.get("layer", "prop") == "floor"


func _ramp_slope_angle(ramp: Dictionary) -> float:
	var from_h: int = int(ramp.get("from", 0))
	var to_h: int = int(ramp.get("to", 0))
	return atan2(float(to_h - from_h) * ExplorationMapLayouts.HEIGHT_STEP, ExplorationMapLayouts.TILE_SIZE)


func _align_decoration_to_ramp(instance: Node3D, ramp: Dictionary, yaw: float, user_scale: float) -> void:
	var angle: float = _ramp_slope_angle(ramp)
	var stretch: float = 1.0 / maxf(cos(angle), 0.15)
	var dir: String = str(ramp.get("dir", "east"))
	var euler: Vector3 = Vector3.ZERO
	var scaled: Vector3 = Vector3.ONE * user_scale
	match dir:
		"west":
			euler.z = -angle
			scaled.x = user_scale * stretch
		"south":
			euler.x = -angle
			scaled.z = user_scale * stretch
		"north":
			euler.x = angle
			scaled.z = user_scale * stretch
		_:
			euler.z = angle
			scaled.x = user_scale * stretch
	instance.rotation = euler
	instance.scale = scaled
	instance.rotate_object_local(Vector3.UP, yaw)


func _decoration_y(entry: Dictionary, surface_y: float, ramp: Variant = null) -> float:
	if _is_water_decoration(entry):
		return surface_y + 0.002 + _decoration_lift(entry)
	if _decoration_follows_ramp(entry, ramp):
		return surface_y + 0.004 + _decoration_lift(entry)
	if entry.get("layer", "prop") == "floor" and entry.get("pack", DEFAULT_DECORATION_PACK) != "nature_kit":
		return surface_y - FLOOR_THICKNESS / 2.0 + _decoration_lift(entry)
	if entry.get("layer", "prop") == "floor":
		return surface_y - 0.002 + _decoration_lift(entry)
	return surface_y + _decoration_lift(entry)


func _decoration_lift(entry: Dictionary) -> float:
	return float(entry.get("elevation", 0)) * ExplorationMapLayouts.HEIGHT_STEP


func _make_water_mesh() -> MeshInstance3D:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = "Water"
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE * ExplorationMapLayouts.TILE_SIZE
	mesh_instance.mesh = plane
	mesh_instance.material_override = _get_water_material()
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh_instance


static func get_shared_water_material() -> ShaderMaterial:
	if _water_material:
		return _water_material
	_water_material = ShaderMaterial.new()
	_water_material.shader = load("res://data/shaders/water.gdshader")
	_water_material.render_priority = -8
	_water_material.set_shader_parameter("shallow_color", Color(0.2285, 0.763, 0.8473, 1.0))
	_water_material.set_shader_parameter("deep_color", Color(0.1383, 0.553, 0.7101, 1.0))
	_water_material.set_shader_parameter("wave_speed", 0.72)
	_water_material.set_shader_parameter("wave_scale", 0.10)
	_water_material.set_shader_parameter("haze_color", Color(0.0843, 0.286, 0.4102, 0.0))
	return _water_material


func _get_water_material() -> ShaderMaterial:
	return get_shared_water_material()


## Resolves a decoration entry's [code]model[/code] + [code]pack[/code] fields into a full
## [code]res://[/code] path. Entries with no [code]pack[/code] field (maps authored before
## a second pack existed) default to [constant DEFAULT_DECORATION_PACK].
## [param entry] A decoration entry ([code]{"model": ..., "pack": ...}[/code])
## [returns] The full resource path to that model's [code].glb[/code] file
func _resolve_decoration_model_path(entry: Dictionary) -> String:
	var pack_id: String = entry.get("pack", DEFAULT_DECORATION_PACK)
	var pack_dir: String = DECORATION_PACK_DIRS.get(pack_id, DECORATION_PACK_DIRS[DEFAULT_DECORATION_PACK])
	return "%s%s.glb" % [pack_dir, entry.get("model", "")]


## Adds a single large flat plane at [constant FLOOR_BASELINE] covering the entire arena
## footprint. This is a safety net that catches any remaining visual gaps the camera might
## see through when looking at height transitions from a steep angle -- e.g. gap tiles,
## the outer edge of the map, or any corner where the column geometry doesn't fully cover
## the background. Uses the level-0 floor color so it blends with low-elevation tiles.
func _add_arena_ground_plane() -> void:
	var map_data: Variant = ExplorationMapLayouts.get_map_data(map_coords)
	if map_data == null:
		return
	var rows: int = int(map_data.get("rows", 0))
	var cols: int = int(map_data.get("cols", 0))
	if rows == 0 or cols == 0:
		return
	add_child(_make_ground_plane(rows, cols))


func _make_ground_plane(rows: int, cols: int) -> MeshInstance3D:
	var plane_w: float = cols * ExplorationMapLayouts.TILE_SIZE
	var plane_d: float = rows * ExplorationMapLayouts.TILE_SIZE
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = "ArenaGroundPlane"
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(plane_w, 0.5, plane_d)
	mesh_instance.mesh = box
	mesh_instance.position = Vector3(0, FLOOR_BASELINE - 0.45, 0)
	_bind_terrain(
		mesh_instance,
		FLOOR_COLORS[0],
		0.0,
		Vector4.ZERO,
		Vector2(plane_w * 0.5, plane_d * 0.5)
	)
	return mesh_instance


func _make_map_placeholder(rows: int, cols: int) -> MeshInstance3D:
	var plane_w: float = cols * ExplorationMapLayouts.TILE_SIZE
	var plane_d: float = rows * ExplorationMapLayouts.TILE_SIZE
	var inset: float = maxf(0.0, -distant_landscape_hole_margin)
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = "MapPlaceholder"
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(maxf(ExplorationMapLayouts.TILE_SIZE, plane_w - inset * 2.0), maxf(ExplorationMapLayouts.TILE_SIZE, plane_d - inset * 2.0))
	mesh_instance.mesh = plane
	mesh_instance.position = Vector3(0.0, FLOOR_BASELINE, 0.0)
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.visibility_range_begin = NEIGHBOR_FAR_VISIBILITY_END
	mesh_instance.visibility_range_begin_margin = NEIGHBOR_FAR_VISIBILITY_FADE
	mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mesh_instance.material_override = _get_map_placeholder_material()
	return mesh_instance


func _get_map_placeholder_material() -> StandardMaterial3D:
	if _map_placeholder_material == null:
		_map_placeholder_material = StandardMaterial3D.new()
	_map_placeholder_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_map_placeholder_material.disable_receive_shadows = true
	_map_placeholder_material.render_priority = -16
	_map_placeholder_material.albedo_color = map_placeholder_color
	return _map_placeholder_material


func _apply_map_placeholder_color() -> void:
	if _map_placeholder_material:
		_map_placeholder_material.albedo_color = map_placeholder_color


func _rebuild_distant_landscape() -> void:
	if _suppress_landscape_rebuild or not _distant_landscape_ready or not is_inside_tree():
		return
	_add_distant_landscape()


func apply_distant_landscape_settings(settings: Dictionary) -> void:
	_suppress_landscape_rebuild = true
	if settings.has("enabled"):
		distant_landscape_enabled = bool(settings.enabled)
	if settings.has("include_neighbors"):
		distant_landscape_include_neighbors = bool(settings.include_neighbors)
	if settings.has("extent"):
		distant_landscape_extent = float(settings.extent)
	if settings.has("surface_height"):
		distant_landscape_surface_height = float(settings.surface_height)
	if settings.has("hole_margin"):
		distant_landscape_hole_margin = float(settings.hole_margin)
	if settings.has("skirt_end"):
		distant_landscape_skirt_end = float(settings.skirt_end)
	if settings.has("hills_start"):
		distant_landscape_hills_start = float(settings.hills_start)
	if settings.has("hills_end"):
		distant_landscape_hills_end = float(settings.hills_end)
	if settings.has("peaks_start"):
		distant_landscape_peaks_start = float(settings.peaks_start)
	if settings.has("peaks_end"):
		distant_landscape_peaks_end = float(settings.peaks_end)
	if settings.has("skirt_height"):
		distant_landscape_skirt_height = float(settings.skirt_height)
	if settings.has("hills_height"):
		distant_landscape_hills_height = float(settings.hills_height)
	if settings.has("peaks_height"):
		distant_landscape_peaks_height = float(settings.peaks_height)
	if settings.has("grass_color"):
		distant_landscape_grass_color = settings.grass_color as Color
	if settings.has("grass_tip_color"):
		distant_landscape_grass_tip_color = settings.grass_tip_color as Color
	if settings.has("rock_color"):
		distant_landscape_rock_color = settings.rock_color as Color
	if settings.has("snow_color"):
		distant_landscape_snow_color = settings.snow_color as Color
	_suppress_landscape_rebuild = false
	if _distant_landscape_ready and is_inside_tree():
		_add_distant_landscape()


func _add_distant_landscape() -> void:
	var existing: Node = get_node_or_null("DistantLandscape")
	if existing:
		existing.free()
	if not distant_landscape_enabled:
		return
	var land: MeshInstance3D = DistantLandscape.make_instance(map_coords, {
		"include_neighbors": distant_landscape_include_neighbors,
		"extent": distant_landscape_extent,
		"surface_height": distant_landscape_surface_height,
		"hole_margin": distant_landscape_hole_margin,
		"skirt_end": distant_landscape_skirt_end,
		"hills_start": distant_landscape_hills_start,
		"hills_end": distant_landscape_hills_end,
		"peaks_start": distant_landscape_peaks_start,
		"peaks_end": distant_landscape_peaks_end,
		"skirt_height": distant_landscape_skirt_height,
		"hills_height": distant_landscape_hills_height,
		"peaks_height": distant_landscape_peaks_height,
		"grass_color": distant_landscape_grass_color,
		"grass_tip_color": distant_landscape_grass_tip_color,
		"rock_color": distant_landscape_rock_color,
		"snow_color": distant_landscape_snow_color,
	})
	land.material_overlay = get_shared_neighbor_haze_material()
	add_child(land)


func _add_cloud_layer() -> void:
	if get_node_or_null("CloudLayer"):
		return
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "CloudLayer"
	var plane := PlaneMesh.new()
	plane.size = Vector2(160.0, 160.0)
	mesh_instance.mesh = plane
	mesh_instance.position = Vector3(0.0, 42.0, 0.0)
	mesh_instance.material_override = get_shared_cloud_layer_material()
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mesh_instance)


static func get_shared_cloud_layer_material() -> ShaderMaterial:
	if _cloud_layer_material:
		return _cloud_layer_material
	_cloud_layer_material = ShaderMaterial.new()
	_cloud_layer_material.shader = load("res://data/shaders/cloud_layer.gdshader")
	_cloud_layer_material.render_priority = 8
	_cloud_layer_material.set_shader_parameter("cloud_amount", 0.0)
	_cloud_layer_material.set_shader_parameter("cloud_opacity", 0.42)
	return _cloud_layer_material


func create_visual_chunk(coords: Vector2i, far_lod: bool = false) -> Node3D:
	var chunk: Node3D = Node3D.new()
	chunk.name = "Neighbor_%d_%d" % [coords.x, coords.y]
	chunk.process_mode = Node.PROCESS_MODE_DISABLED
	var map_data: Variant = ExplorationMapLayouts.get_map_data(coords)
	if map_data == null:
		return chunk
	var grid: Variant = map_data.get("terrain")
	if grid == null or not (grid is Array) or (grid as Array).is_empty():
		return chunk
	var terrain: Array = grid as Array
	var saved_coords: Vector2i = map_coords
	map_coords = coords
	var saved_walkways: Dictionary = _walkway_lookup
	var decoration_data_by_cell: Dictionary = _build_decoration_data_by_cell(map_data.get("decorations"))
	var ramp_data_by_cell: Dictionary = _build_ramp_data_by_cell(map_data.get("ramps"))
	var walkway_data_by_cell: Dictionary = _build_walkway_data_by_cell(map_data.get("walkways"))
	_walkway_lookup = walkway_data_by_cell
	var gap_cells: Dictionary = _build_gap_cells(map_data.get("gaps"))
	var decorations_node: Node3D = Node3D.new()
	decorations_node.name = "Decorations"
	chunk.add_child(decorations_node)
	var floors_node: Node3D = Node3D.new()
	floors_node.name = "Floors"
	chunk.add_child(floors_node)
	var rows: int = terrain.size()
	var cols: int = (terrain[0] as Array).size()
	var half_width: float = (cols - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	var half_depth: float = (rows - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	var deco_batches: Dictionary = {}
	var water_xforms: Array[Transform3D] = []
	var floor_batches: Dictionary = {}
	var walkway_xforms: Array[Transform3D] = []
	for row: int in range(rows):
		var row_cells: Array = terrain[row] as Array
		for col: int in range(cols):
			var level: int = int(row_cells[col])
			var cell: Vector2i = Vector2i(row, col)
			var world_x: float = col * ExplorationMapLayouts.TILE_SIZE - half_width
			var world_z: float = row * ExplorationMapLayouts.TILE_SIZE - half_depth
			var ramp: Variant = ramp_data_by_cell.get(cell)
			var walkway: Variant = walkway_data_by_cell.get(cell)
			var is_gap: bool = level == ExplorationMapLayouts.EMPTY or gap_cells.has(cell)
			var entries: Array = decoration_data_by_cell.get(cell, [])
			if is_gap and not (ramp is Dictionary) and not (walkway is Dictionary):
				_queue_chunk_decorations(deco_batches, water_xforms, entries, world_x, _cell_surface_y(level, null), world_z, null, cell, far_lod)
				continue
			var tile_y: float = _cell_surface_y(level, ramp, walkway)
			var has_floor_override: bool = false
			for entry: Dictionary in entries:
				if entry.get("layer", "prop") == "floor" and not _is_water_decoration(entry):
					has_floor_override = true
					break
			var edges: Vector4 = _path_edges_for_cell(cell, walkway_data_by_cell)
			if walkway is Dictionary:
				walkway_xforms.append(Transform3D(Basis.IDENTITY, Vector3(world_x, tile_y + 0.002, world_z)))
			elif ramp is Dictionary:
				var ramp_mesh: MeshInstance3D = _make_ramp_floor_mesh(
					int(ramp.get("from", 0)),
					int(ramp.get("to", 0)),
					str(ramp.get("dir", "east")),
					tile_y,
					edges
				)
				ramp_mesh.position = Vector3(world_x, tile_y, world_z)
				floors_node.add_child(ramp_mesh)
			elif not has_floor_override:
				_queue_chunk_floor(floor_batches, level, edges, world_x, tile_y, world_z)
			_queue_chunk_decorations(deco_batches, water_xforms, entries, world_x, _cell_surface_y(level, ramp), world_z, ramp, cell, far_lod)
	_emit_chunk_floor_batches(floors_node, floor_batches)
	if not walkway_xforms.is_empty():
		var walkway_node: MultiMeshInstance3D = _make_chunk_multimesh(_get_chunk_walkway_mesh(), walkway_xforms, null)
		walkway_node.name = "Walkways"
		_bind_terrain(walkway_node, PATH_COLOR, 1.0, Vector4.ZERO, TERRAIN_WALKWAY_EXTENT)
		floors_node.add_child(walkway_node)
	_emit_chunk_deco_batches(decorations_node, deco_batches)
	if not water_xforms.is_empty():
		var water_node: MultiMeshInstance3D = _make_chunk_multimesh(_get_chunk_water_mesh(), water_xforms, _get_water_material())
		water_node.name = "Water"
		decorations_node.add_child(water_node)
	chunk.add_child(_make_ground_plane(rows, cols))
	_place_tile_lights(chunk, map_data, half_width, half_depth, ramp_data_by_cell, walkway_data_by_cell, terrain)
	if far_lod:
		chunk.add_child(_make_map_placeholder(rows, cols))
	_apply_neighbor_haze(chunk)
	if far_lod:
		_apply_far_visibility(chunk)
	map_coords = saved_coords
	_walkway_lookup = saved_walkways
	return chunk


func spawn_neighbor_previews(host: Node3D) -> void:
	var origin: Vector2i = map_coords
	var origin_half: Vector2 = ExplorationMapLayouts.get_half_extent(origin)
	if origin_half == Vector2.ZERO:
		return
	var existing: Node = host.get_node_or_null("NeighborMaps")
	if existing:
		existing.free()
	var root: Node3D = Node3D.new()
	root.name = "NeighborMaps"
	host.add_child(root)
	for coords: Vector2i in ExplorationMapLayouts.list_map_coords():
		if coords == origin:
			continue
		var far_lod: bool = maxi(absi(coords.x - origin.x), absi(coords.y - origin.y)) >= NEIGHBOR_FAR_DISTANCE
		var chunk: Node3D = create_visual_chunk(coords, far_lod)
		chunk.position = ExplorationMapLayouts.world_origin_offset(origin, coords)
		root.add_child(chunk)


func _queue_chunk_floor(batches: Dictionary, level: int, edges: Vector4, world_x: float, tile_y: float, world_z: float) -> void:
	var edge_key: int = int(edges.x) | (int(edges.y) << 1) | (int(edges.z) << 2) | (int(edges.w) << 3)
	var key: String = "%d_%d" % [level, edge_key]
	var batch: Dictionary
	if batches.has(key):
		batch = batches[key]
	else:
		var col_height: float = float(level) * ExplorationMapLayouts.HEIGHT_STEP - FLOOR_BASELINE
		batch = {
			"mesh": _get_chunk_floor_mesh(level),
			"level": level,
			"edges": edges,
			"col_height": col_height,
			"xforms": [],
		}
		batches[key] = batch
	var xforms: Array = batch["xforms"]
	var col_height: float = float(batch["col_height"])
	xforms.append(Transform3D(Basis.IDENTITY, Vector3(world_x, tile_y - col_height * 0.5, world_z)))


func _emit_chunk_floor_batches(floors_node: Node3D, batches: Dictionary) -> void:
	for key: Variant in batches.keys():
		var batch: Dictionary = batches[key]
		var xforms: Array = batch["xforms"]
		if xforms.is_empty():
			continue
		var typed: Array[Transform3D] = _to_transform_array(xforms)
		var node: MultiMeshInstance3D = _make_chunk_multimesh(batch["mesh"] as Mesh, typed, null)
		node.name = "Floors_%s" % str(key)
		_bind_terrain(
			node,
			FLOOR_COLORS[clampi(int(batch["level"]), 0, FLOOR_COLORS.size() - 1)],
			0.0,
			batch["edges"] as Vector4,
			TERRAIN_TILE_EXTENT
		)
		floors_node.add_child(node)


func _queue_chunk_decorations(
	batches: Dictionary,
	water_xforms: Array[Transform3D],
	entries: Array,
	world_x: float,
	surface_y: float,
	world_z: float,
	ramp: Variant,
	_cell: Vector2i,
	far_lod: bool
) -> void:
	for i: int in range(entries.size()):
		var entry: Dictionary = entries[i]
		var y: float = _decoration_y(entry, surface_y, ramp) + _floor_stack_lift(entry, entries, i)
		var nudge_e: float = clampf(float(entry.get("nudge_e", 0.0)), -0.45, 0.45)
		var nudge_n: float = clampf(float(entry.get("nudge_n", 0.0)), -0.45, 0.45)
		var world_pos: Vector3 = Vector3(world_x + nudge_e, y, world_z - nudge_n)
		if _is_water_decoration(entry):
			water_xforms.append(_decoration_world_transform(entry, world_pos, ramp))
			continue
		var model_path: String = _resolve_decoration_model_path(entry)
		if not ResourceLoader.exists(model_path):
			continue
		var flatten_y: float = NATURE_KIT_PIVOT_Y if entry.get("pack", DEFAULT_DECORATION_PACK) == "nature_kit" else 0.0
		var surfaces: Array = (
			DecorationMeshCache.get_primary_surfaces(model_path, flatten_y)
			if far_lod
			else DecorationMeshCache.get_surfaces(model_path, flatten_y)
		)
		var root_xform: Transform3D = _decoration_world_transform(entry, world_pos, ramp)
		for s: int in range(surfaces.size()):
			var surf: Dictionary = surfaces[s]
			var mesh: Mesh = surf.get("mesh") as Mesh
			if mesh == null:
				continue
			var batch_key: String = "%s|%d" % [model_path, s]
			var batch: Dictionary
			if batches.has(batch_key):
				batch = batches[batch_key]
			else:
				batch = {"mesh": mesh, "material": surf.get("material"), "xforms": []}
				batches[batch_key] = batch
			var xforms: Array = batch["xforms"]
			var local_xform: Transform3D = surf.get("xform", Transform3D.IDENTITY)
			xforms.append(root_xform * local_xform)


func _emit_chunk_deco_batches(parent: Node3D, batches: Dictionary) -> void:
	for key: Variant in batches.keys():
		var batch: Dictionary = batches[key]
		var xforms: Array = batch["xforms"]
		if xforms.is_empty():
			continue
		var node: MultiMeshInstance3D = _make_chunk_multimesh(
			batch["mesh"] as Mesh,
			_to_transform_array(xforms),
			batch.get("material") as Material
		)
		parent.add_child(node)


func _decoration_world_transform(entry: Dictionary, world_pos: Vector3, ramp: Variant) -> Transform3D:
	var dummy: Node3D = Node3D.new()
	dummy.position = world_pos
	var yaw: float = deg_to_rad(float(entry.get("rotation", 0)))
	var user_scale: float = float(entry.get("scale", 0.0))
	if user_scale <= 0.0:
		user_scale = 1.0
	if _decoration_follows_ramp(entry, ramp):
		_align_decoration_to_ramp(dummy, ramp as Dictionary, yaw, user_scale)
	else:
		dummy.rotation.y = yaw
		dummy.scale = Vector3.ONE * user_scale
	var xform: Transform3D = dummy.transform
	dummy.free()
	return xform


func _make_chunk_multimesh(mesh: Mesh, xforms: Array[Transform3D], material: Material) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = mm
	if material != null:
		var mesh_mat: Material = mesh.surface_get_material(0) if mesh.get_surface_count() > 0 else null
		if mesh_mat != material:
			node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _to_transform_array(values: Array) -> Array[Transform3D]:
	var typed: Array[Transform3D] = []
	typed.resize(values.size())
	for i: int in range(values.size()):
		typed[i] = values[i] as Transform3D
	return typed


func _get_chunk_floor_mesh(level: int) -> BoxMesh:
	if _chunk_floor_meshes.has(level):
		return _chunk_floor_meshes[level] as BoxMesh
	var tile_surface_y: float = float(maxi(level, 0)) * ExplorationMapLayouts.HEIGHT_STEP
	var col_height: float = tile_surface_y - FLOOR_BASELINE
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(
		ExplorationMapLayouts.TILE_SIZE * 1.01,
		col_height,
		ExplorationMapLayouts.TILE_SIZE * 1.01
	)
	_chunk_floor_meshes[level] = box
	return box


func _get_chunk_water_mesh() -> PlaneMesh:
	if _chunk_water_mesh:
		return _chunk_water_mesh
	_chunk_water_mesh = PlaneMesh.new()
	_chunk_water_mesh.size = Vector2.ONE * ExplorationMapLayouts.TILE_SIZE
	return _chunk_water_mesh


func _get_chunk_walkway_mesh() -> PlaneMesh:
	if _chunk_walkway_mesh:
		return _chunk_walkway_mesh
	_chunk_walkway_mesh = PlaneMesh.new()
	_chunk_walkway_mesh.size = Vector2.ONE * ExplorationMapLayouts.TILE_SIZE * 0.92
	return _chunk_walkway_mesh


func _apply_far_visibility(node: Node) -> void:
	if node.name == "MapPlaceholder" or node.name == "ArenaGroundPlane":
		return
	if node is GeometryInstance3D:
		var geom: GeometryInstance3D = node as GeometryInstance3D
		geom.visibility_range_end = NEIGHBOR_FAR_VISIBILITY_END
		geom.visibility_range_end_margin = NEIGHBOR_FAR_VISIBILITY_FADE
		geom.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	elif node is Light3D:
		var light: Light3D = node as Light3D
		light.distance_fade_enabled = true
		light.distance_fade_begin = NEIGHBOR_FAR_VISIBILITY_END - NEIGHBOR_FAR_VISIBILITY_FADE
		light.distance_fade_length = NEIGHBOR_FAR_VISIBILITY_FADE
	for child: Node in node.get_children():
		_apply_far_visibility(child)


func _add_static_actor_sprite(parent: Node3D, tile_pos: Vector3, sprite_path: String) -> void:
	if sprite_path == "" or not ResourceLoader.exists(sprite_path):
		return
	var sprite: Sprite3D = Sprite3D.new()
	sprite.texture = load(sprite_path)
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	var tex: Texture2D = sprite.texture
	var cell: int = 128
	if tex and tex.get_height() >= 2:
		cell = tex.get_height() / 2
	sprite.vframes = 2
	sprite.hframes = 1
	if tex:
		sprite.hframes = maxi(1, int(tex.get_width() / cell))
	sprite.frame = 0
	sprite.position = tile_pos + Vector3(0.0, 0.5, 0.0)
	parent.add_child(sprite)


static func get_shared_neighbor_haze_material() -> StandardMaterial3D:
	if _neighbor_haze_material:
		return _neighbor_haze_material
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.0843, 0.286, 0.4102, 0.0)
	mat.disable_receive_shadows = true
	_neighbor_haze_material = mat
	return mat


func _get_neighbor_haze_material() -> StandardMaterial3D:
	return get_shared_neighbor_haze_material()


func _apply_neighbor_haze(node: Node) -> void:
	if node.name == "TileLights" or node.name == "MapPlaceholder":
		return
	if node is Sprite3D:
		_frost_neighbor_sprite(node as Sprite3D)
	elif node is GeometryInstance3D:
		var geom: GeometryInstance3D = node as GeometryInstance3D
		geom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _is_water_mesh(geom):
			_frost_neighbor_water(geom)
		elif geom.material_overlay != _shared_terrain_material():
			geom.material_overlay = _get_neighbor_haze_material()
	for child: Node in node.get_children():
		_apply_neighbor_haze(child)


func _is_water_mesh(geom: GeometryInstance3D) -> bool:
	if geom.name == "Water":
		return true
	var mat: Material = geom.material_override
	return mat is ShaderMaterial and (mat as ShaderMaterial).shader == get_shared_water_material().shader


func _frost_neighbor_water(geom: GeometryInstance3D) -> void:
	var haze: Color = get_shared_neighbor_haze_material().albedo_color
	get_shared_water_material().set_shader_parameter("haze_color", haze)
	geom.set_instance_shader_parameter("haze_amount", 1.0)
	geom.material_overlay = null


func _frost_neighbor_sprite(sprite: Sprite3D) -> void:
	sprite.modulate = Color(0.55, 0.62, 0.78)
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if sprite.texture == null:
		return
	if _neighbor_sprite_frost_shader == null:
		_neighbor_sprite_frost_shader = load("res://data/shaders/neighbor_sprite_frost.gdshader")
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _neighbor_sprite_frost_shader
	mat.set_shader_parameter("sprite_tex", sprite.texture)
	mat.set_shader_parameter("frost_color", get_shared_neighbor_haze_material().albedo_color)
	sprite.material_override = mat
