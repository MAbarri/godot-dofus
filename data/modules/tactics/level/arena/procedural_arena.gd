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
## Set per-map in each exploration level .tscn file.
@export var map_coords: Vector2i = Vector2i.ZERO

## Whether to show mobs' visible markers (see [method _attach_mob_markers]).[br]
## True for exploration (mobs should be seen before you walk into them), false for combat
## (see [code]combat_level_template.tscn[/code]) -- a fight only shows its own participants,
## not the other mobs still roaming the same map's terrain.
@export var show_mob_markers: bool = true
var wanderers: Array[ExplorationWanderer] = []

## Folders containing the grid-aligned decoration models a map's [code]decorations[/code]
## data can reference by name (e.g. [code]{"model": "wall", "pack": "mini_arena"}[/code] ->
## this dictionary's "mini_arena" folder's [code]wall.glb[/code]).[br]
## A decoration entry with no [code]pack[/code] field defaults to "mini_arena" (see
## [method _resolve_decoration_model_path]), so maps authored before this dictionary grew
## a second pack keep working unchanged.[br]
## - "mini_arena": Kenney "Mini Arena" kit (CC0), natively sized to exactly this project's
##   1-meter tile grid -- no rescaling needed.[br]
## - "nature_kit": Kenney "Nature Kit" (CC0) -- organic props (trees, rocks, cliffs, etc.),
##   not grid-uniform, but placed the same way (centered on the tile) -- a non-uniform
##   prop sitting on a 1x1 tile is a normal look, not an error.
const DECORATION_PACK_DIRS: Dictionary = {
	"mini_arena": "res://assets/models/kenney_mini_arena/",
	"nature_kit": "res://assets/models/kenney_nature_kit/",
}
## Which pack a decoration entry belongs to when its data has no explicit [code]pack[/code] field.
const DEFAULT_DECORATION_PACK: String = "mini_arena"

## Thickness of the always-visible floor block under each tile, in meters.
## This is only the cap thickness for level-0 tiles; higher tiles extend further
## down as full columns to avoid side gaps (see [method _make_floor_mesh]).
const FLOOR_THICKNESS: float = 0.1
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
	_attach_mob_markers()
	_attach_npc_markers()
	_add_arena_ground_plane()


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
## [method _place_decorations_for_cell]) -- on ANY cell, gap or walkable, since a decoration
## placed on a gap cell is exactly how a map marks an "obstacle": the cell already has no
## walkable tile (nothing new needed for blocking), this just gives that empty space a
## visual explanation (a wall, rock, etc. standing there).
func _generate_tiles() -> void:
	var map_data: Variant = ExplorationMapLayouts.get_map_data(map_coords)
	if map_data == null:
		push_error("ProceduralTacticsArena: no layout registered for map_coords %s" % map_coords)
		return
	
	var grid: Array = map_data.get("terrain")
	var spawn_groups_by_cell: Dictionary = _build_spawn_groups_by_cell(map_data.get("combat_spawns"))
	var mob_data_by_cell: Dictionary = _build_mob_data_by_cell(map_data.get("mobs"))
	var npc_data_by_cell: Dictionary = _build_npc_data_by_cell(map_data.get("npcs"))
	var decoration_data_by_cell: Dictionary = _build_decoration_data_by_cell(map_data.get("decorations"))
	var ramp_data_by_cell: Dictionary = _build_ramp_data_by_cell(map_data.get("ramps"))
	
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
			if level == ExplorationMapLayouts.EMPTY and not (ramp is Dictionary):
				# No tile at this grid cell -- leaves a gap/pit. Any decoration here is
				# necessarily an "obstacle" look (no walkable tile exists regardless), sitting
				# at ground level since a gap has no height value of its own.
				if decoration_data_by_cell.has(cell):
					_place_decorations_for_cell(decorations_node, decoration_data_by_cell[cell], Vector3(world_x, 0.0, world_z))
				continue
			var surface_y: float = _cell_surface_y(level, ramp)
			
			var mesh_instance: MeshInstance3D = MeshInstance3D.new()
			mesh_instance.name = "Tile_%d_%d" % [row, col]
			
			if ramp is Dictionary:
				mesh_instance.mesh = _make_ramp_plane_mesh(ramp)
				mesh_instance.set_meta("is_ramp", true)
				mesh_instance.set_meta("ramp_from", int(ramp.get("from", 0)))
				mesh_instance.set_meta("ramp_to", int(ramp.get("to", 0)))
				mesh_instance.set_meta("ramp_dir", str(ramp.get("dir", "east")))
			else:
				var plane: PlaneMesh = PlaneMesh.new()
				plane.size = Vector2.ONE * ExplorationMapLayouts.TILE_SIZE * 1.01
				mesh_instance.mesh = plane
			
			mesh_instance.position = Vector3(world_x, surface_y, world_z)
			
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
				var has_floor_override: bool = entries.any(func(e: Dictionary) -> bool: return e.get("layer", "prop") == "floor")
				if has_floor_override:
					# Tells _attach_floor_meshes() to skip building the default colored
					# box for this tile -- the decoration model below replaces it.
					mesh_instance.set_meta("has_custom_floor", true)
				
				var floor_y: float = surface_y - FLOOR_THICKNESS / 2.0
				for entry: Dictionary in entries:
					var y: float = floor_y if entry.get("layer", "prop") == "floor" else surface_y
					_place_decorations_for_cell(decorations_node, [entry], Vector3(world_x, y, world_z))
			
			tiles_node.add_child(mesh_instance)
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


func _cell_surface_y(level: int, ramp: Variant) -> float:
	if ramp is Dictionary:
		return (int(ramp.get("from", 0)) + int(ramp.get("to", 0))) * ExplorationMapLayouts.HEIGHT_STEP * 0.5
	return float(level) * ExplorationMapLayouts.HEIGHT_STEP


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
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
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


func _make_ramp_floor_mesh(from_h: int, to_h: int, dir: String, mid_y: float) -> MeshInstance3D:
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
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = FLOOR_COLORS[clampi(from_h, 0, FLOOR_COLORS.size() - 1)]
	material.roughness = 0.9
	floor_instance.material_override = material
	return floor_instance


## Adds a "Floor" mesh as a child of every already-converted [TacticsTile], recovering
## each tile's height level from its own Y position (set in [method _generate_tiles]).[br]
## Skips any tile tagged [code]has_custom_floor[/code] -- [method _generate_tiles] already
## placed a decoration-model floor replacement for it (see [member DECORATION_PACK_DIRS]).
func _attach_floor_meshes() -> void:
	for tile: TacticsTile in $Tiles.get_children():
		if tile.get_meta("has_custom_floor", false):
			continue
		if tile.get_meta("is_ramp", false):
			tile.add_child(_make_ramp_floor_mesh(
				int(tile.get_meta("ramp_from", 0)),
				int(tile.get_meta("ramp_to", 0)),
				str(tile.get_meta("ramp_dir", "east")),
				tile.position.y
			))
			continue
		var level: int = roundi(tile.position.y / ExplorationMapLayouts.HEIGHT_STEP)
		tile.add_child(_make_floor_mesh(level))
		tile.add_child(_make_textured_floor_overlay(tile.position))


## Builds the always-visible ground block for a tile, colored by its height level.[br]
## The box extends from the tile surface all the way down to [constant FLOOR_BASELINE],
## making each tile a solid column -- this closes any visible side gaps between
## adjacent tiles at different height levels (which a thin cap would leave open).[br]
## Sits just below the tile's own position so it doesn't z-fight with the hover/reachable
## overlay [TacticsTile] draws on the "Tile" mesh.
## [param level] The grid height level of the tile this floor belongs to
## [returns] A MeshInstance3D named "Floor" (deliberately NOT "Tile", so [TacticsTile]
## never manages its visibility)
func _make_floor_mesh(level: int) -> MeshInstance3D:
	var floor_instance: MeshInstance3D = MeshInstance3D.new()
	floor_instance.name = "Floor"
	
	# Column height = distance from this tile's surface down to the shared baseline.
	# For level 0: 0.0 - FLOOR_BASELINE = 0.15m  (a thin cap)
	# For level 1: 0.5 - FLOOR_BASELINE = 0.65m  (fills the full gap below)
	# For level N: N*0.5 - FLOOR_BASELINE
	var tile_surface_y: float = level * ExplorationMapLayouts.HEIGHT_STEP
	var col_height: float = tile_surface_y - FLOOR_BASELINE
	
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(
		ExplorationMapLayouts.TILE_SIZE * 1.01,
		col_height,
		ExplorationMapLayouts.TILE_SIZE * 1.01,
	)
	floor_instance.mesh = box
	# Centre the column between the tile surface and the baseline
	floor_instance.position = Vector3(0, -col_height / 2.0, 0)
	
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = FLOOR_COLORS[clampi(level, 0, FLOOR_COLORS.size() - 1)]
	material.roughness = 0.9
	floor_instance.material_override = material
	
	return floor_instance


## Adds a Kenney floor.glb or floor-detail.glb model as a visual surface overlay
## on top of the structural colour box. Alternates between the two variants using
## a seed derived from the tile's world position, so the same map always looks
## identical across reloads but different tiles get different variants.
## [param tile_world_pos] The tile's world position — used to seed the variant choice
## [returns] A Node3D named "FloorOverlay" sitting at the tile surface (position zero,
## relative to the parent TacticsTile)
func _make_textured_floor_overlay(tile_world_pos: Vector3) -> Node3D:
	const FLOOR_MODELS: Array[String] = [
		"res://assets/models/kenney_mini_arena/floor.glb",
		"res://assets/models/kenney_mini_arena/floor-detail.glb",
	]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(str(map_coords) + str(tile_world_pos.x) + str(tile_world_pos.z))
	var model_path: String = FLOOR_MODELS[rng.randi() % FLOOR_MODELS.size()]
	var overlay: Node3D = load(model_path).instantiate()
	overlay.name = "FloorOverlay"
	overlay.position = Vector3(0, -0.002, 0)
	_apply_outline(overlay)
	return overlay


## Adds a visible marker on every already-converted [TacticsTile] tagged "mob_tile" (see
## [method _generate_tiles]), so mobs are visible during exploration before the leader
## walks into them. Uses the mob roster's first enemy type's own sprite texture as the
## marker -- e.g. a mob whose roster starts with "skeleton" is shown as a skeleton.[br]
## Does nothing if [member show_mob_markers] is false (combat arenas).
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
		var stats_path: String = "res://data/models/world/stats/mob/%s.tres" % roster[0]
		if not ResourceLoader.exists(stats_path):
			push_error("ProceduralTacticsArena: unknown enemy type id '%s' in mob roster" % roster[0])
			continue
		var stats: StatsResource = load(stats_path)
		var wanderer: ExplorationWanderer = ExplorationWanderer.new()
		root.add_child(wanderer)
		wanderer.setup_mob(tile, stats.sprite, roster)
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


## Instantiates one grid-snapped decoration model per entry in [param entries], parented
## under [param parent_node] (the arena's dedicated "Decorations" node -- see
## [method _generate_tiles]), at the given world position. Rotation is grid-snapped
## (degrees around Y only); there is no free scale -- every decoration is placed at its
## model's native size (see [member DECORATION_PACK_DIRS] for why that's fine even for
## non-grid-uniform packs like "nature_kit").
## [param parent_node] The "Decorations" [Node3D] to add the instantiated model(s) under
## [param entries] One or more decoration entries (each: model/rotation/layer/pack) sharing [param world_position]
## [param world_position] The exact world position to place each entry's model at
## Cached outline ShaderMaterial — loaded once, shared across all decoration instances.
var _outline_material: ShaderMaterial = null
var _neighbor_haze_material: StandardMaterial3D = null


## Returns the shared outline ShaderMaterial, creating it on first call.
func _get_outline_material() -> ShaderMaterial:
	if _outline_material:
		return _outline_material
	_outline_material = ShaderMaterial.new()
	_outline_material.shader = load("res://data/shaders/outline.gdshader")
	return _outline_material


## Recursively walks [param node] and sets the outline shader as [code]next_pass[/code]
## on every [MeshInstance3D] surface found. Safe to call on any GLB instance root —
## handles both surface-override materials and mesh-baked materials.
## Skips surfaces that already have a next_pass set.
func _apply_outline(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_inst: MeshInstance3D = node as MeshInstance3D
		# Check surface override materials first
		for i: int in range(mesh_inst.get_surface_override_material_count()):
			var mat: Material = mesh_inst.get_active_material(i)
			if mat and not mat.next_pass:
				mat.next_pass = _get_outline_material()
		# Also check mesh-baked materials (common in Kenney GLBs)
		if mesh_inst.mesh:
			for i: int in range(mesh_inst.mesh.get_surface_count()):
				var mat: Material = mesh_inst.mesh.surface_get_material(i)
				if mat and not mat.next_pass:
					mat.next_pass = _get_outline_material()
	for child: Node in node.get_children():
		_apply_outline(child)


func _place_decorations_for_cell(parent_node: Node3D, entries: Array, world_position: Vector3) -> void:
	for entry: Dictionary in entries:
		var model_path: String = _resolve_decoration_model_path(entry)
		if not ResourceLoader.exists(model_path):
			push_error("ProceduralTacticsArena: unknown decoration model '%s' in pack '%s' (looked for %s)" % [entry.get("model", ""), entry.get("pack", DEFAULT_DECORATION_PACK), model_path])
			continue

		var instance: Node3D = load(model_path).instantiate()
		instance.position = world_position
		var base_rot: float = deg_to_rad(float(entry.get("rotation", 0)))
		instance.rotation.y = base_rot

		# Randomize organic props only — mini_arena walls/floors must stay grid-aligned
		if entry.get("pack", DEFAULT_DECORATION_PACK) == "nature_kit":
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			# Seed is deterministic per map + cell so reloads always look identical
			rng.seed = hash(str(map_coords) + str(entry.get("row", 0)) + str(entry.get("col", 0)))
			instance.rotation.y = base_rot + deg_to_rad(rng.randf_range(-15.0, 15.0))
			instance.scale = Vector3.ONE * rng.randf_range(0.85, 1.15)

		parent_node.add_child(instance)
		_apply_outline(instance)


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
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = FLOOR_COLORS[0]
	material.roughness = 0.9
	mesh_instance.material_override = material
	return mesh_instance


func create_visual_chunk(coords: Vector2i) -> Node3D:
	var chunk: Node3D = Node3D.new()
	chunk.name = "Neighbor_%d_%d" % [coords.x, coords.y]
	chunk.process_mode = Node.PROCESS_MODE_DISABLED
	var map_data: Variant = ExplorationMapLayouts.get_map_data(coords)
	if map_data == null:
		return chunk
	var grid: Variant = map_data.get("terrain")
	if grid == null or not (grid is Array) or grid.is_empty():
		return chunk
	var saved_coords: Vector2i = map_coords
	map_coords = coords
	var mob_data_by_cell: Dictionary = _build_mob_data_by_cell(map_data.get("mobs"))
	var npc_data_by_cell: Dictionary = _build_npc_data_by_cell(map_data.get("npcs"))
	var decoration_data_by_cell: Dictionary = _build_decoration_data_by_cell(map_data.get("decorations"))
	var ramp_data_by_cell: Dictionary = _build_ramp_data_by_cell(map_data.get("ramps"))
	var decorations_node: Node3D = Node3D.new()
	decorations_node.name = "Decorations"
	chunk.add_child(decorations_node)
	var floors_node: Node3D = Node3D.new()
	floors_node.name = "Floors"
	chunk.add_child(floors_node)
	var actors_node: Node3D = Node3D.new()
	actors_node.name = "Actors"
	chunk.add_child(actors_node)
	var rows: int = grid.size()
	var cols: int = grid[0].size()
	var half_width: float = (cols - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	var half_depth: float = (rows - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	for row: int in range(rows):
		for col: int in range(cols):
			var level: int = int(grid[row][col])
			var cell: Vector2i = Vector2i(row, col)
			var world_x: float = col * ExplorationMapLayouts.TILE_SIZE - half_width
			var world_z: float = row * ExplorationMapLayouts.TILE_SIZE - half_depth
			var ramp: Variant = ramp_data_by_cell.get(cell)
			if level == ExplorationMapLayouts.EMPTY and not (ramp is Dictionary):
				if decoration_data_by_cell.has(cell):
					_place_decorations_for_cell(decorations_node, decoration_data_by_cell[cell], Vector3(world_x, 0.0, world_z))
				continue
			var tile_y: float = _cell_surface_y(level, ramp)
			var cell_root: Node3D = Node3D.new()
			cell_root.position = Vector3(world_x, tile_y, world_z)
			floors_node.add_child(cell_root)
			var entries: Array = decoration_data_by_cell.get(cell, [])
			var has_floor_override: bool = false
			for entry: Dictionary in entries:
				if entry.get("layer", "prop") == "floor":
					has_floor_override = true
					break
			if not has_floor_override:
				if ramp is Dictionary:
					cell_root.add_child(_make_ramp_floor_mesh(
						int(ramp.get("from", 0)),
						int(ramp.get("to", 0)),
						str(ramp.get("dir", "east")),
						tile_y
					))
				else:
					cell_root.add_child(_make_floor_mesh(level))
					cell_root.add_child(_make_textured_floor_overlay(cell_root.position))
			if not entries.is_empty():
				var floor_y: float = tile_y - FLOOR_THICKNESS / 2.0
				for entry: Dictionary in entries:
					var y: float = floor_y if entry.get("layer", "prop") == "floor" else tile_y
					_place_decorations_for_cell(decorations_node, [entry], Vector3(world_x, y, world_z))
			if mob_data_by_cell.has(cell):
				var roster: Array = mob_data_by_cell[cell].get("roster", [])
				if not roster.is_empty():
					var stats_path: String = "res://data/models/world/stats/mob/%s.tres" % roster[0]
					if ResourceLoader.exists(stats_path):
						var stats: StatsResource = load(stats_path)
						_add_static_actor_sprite(actors_node, Vector3(world_x, tile_y, world_z), stats.sprite)
			if npc_data_by_cell.has(cell):
				var npc: Dictionary = npc_data_by_cell[cell]
				var sprite_path: String = str(npc.get("sprite", ""))
				if sprite_path != "" and ResourceLoader.exists(sprite_path):
					_add_static_actor_sprite(actors_node, Vector3(world_x, tile_y, world_z), sprite_path)
	chunk.add_child(_make_ground_plane(rows, cols))
	_apply_neighbor_haze(chunk)
	map_coords = saved_coords
	return chunk


func _add_static_actor_sprite(parent: Node3D, tile_pos: Vector3, sprite_path: String) -> void:
	if sprite_path == "" or not ResourceLoader.exists(sprite_path):
		return
	var sprite: Sprite3D = Sprite3D.new()
	sprite.texture = load(sprite_path)
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	sprite.vframes = 2
	sprite.frame = 0
	sprite.position = tile_pos + Vector3(0.0, 0.602, 0.0)
	parent.add_child(sprite)


func _get_neighbor_haze_material() -> StandardMaterial3D:
	if _neighbor_haze_material:
		return _neighbor_haze_material
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.46, 0.54, 0.72, 0.4)
	mat.disable_receive_shadows = true
	_neighbor_haze_material = mat
	return mat


func _apply_neighbor_haze(node: Node) -> void:
	if node is Sprite3D:
		(node as Sprite3D).modulate = Color(0.55, 0.62, 0.78)
	elif node is GeometryInstance3D:
		var geom: GeometryInstance3D = node as GeometryInstance3D
		geom.material_overlay = _get_neighbor_haze_material()
		geom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		_apply_neighbor_haze(child)
