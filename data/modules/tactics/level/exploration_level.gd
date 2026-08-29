class_name ExplorationLevel
extends Node3D
## Free-roam, tile-based exploration mode.
##
## Unlike [TacticsLevel], there is no turn system -- the player clicks a tile
## and the leader pawn walks there. Movement, pathfinding and the camera all
## reuse the same building blocks as combat ([TacticsArena], [TacticsPawn],
## [TacticsCamera]); this level simply drives them with a much simpler
## click-to-move state machine instead of the turn-stage system.
##
## Maps are addressed by (x, y) coordinates (see data/main.gd). ANY tile that
## sits on the edge of the map (i.e. has no neighbor tile in a given compass
## direction -- detected automatically via [TacticsTileRaycast]) acts as a
## transition tile: arriving there emits [signal transition_requested] so the
## level loader can swap in the neighboring map. The new map picks the
## closest-matching tile along the shared edge, so crossings feel seamless
## even if the two maps aren't perfectly symmetric.
##
## Dependencies: [TacticsArena], [TacticsExplorer], [TacticsPawn], [TacticsTile]

## Emitted when the leader pawn steps onto a border tile with a neighboring map available.
## [param map_delta] The (x, y) offset of the neighboring map to load
## [param entry_direction] The compass direction the leader is entering the new map from
## (i.e. the edge of the new map it should appear on)
## [param edge_fraction] Normalised 0..1 fraction of where along the shared edge the
## crossing happened (0 = north/west end, 1 = south/east end). Map-size and gap-layout
## independent -- replaces the previous raw world-space Vector3 reference position.
signal transition_requested(map_delta: Vector2i, entry_direction: String, edge_fraction: float)

## Emitted when the leader pawn steps onto a mob's tile (see [ProceduralTacticsArena]'s
## "mob_tile" group/metadata). Combat happens on this SAME map/coordinates -- unlike
## [signal transition_requested], there is no map change involved here.
## [param roster] The mob's enemy-type ids (e.g. ["skeleton", "skeleton_mage"]), ≤ 8 entries
## [param mob_id] Stable encounter id used for defeat / respawn tracking (empty for NPC fights)
signal mob_encountered(roster: Array, mob_id: String)
signal leader_ready

## Maps a compass direction to its map coordinate delta.[br]
## East/West move along the map's X axis, North/South move along the map's Y axis.
const DIRECTION_DELTAS: Dictionary = {
	"east": Vector2i(1, 0),
	"west": Vector2i(-1, 0),
	"north": Vector2i(0, -1),
	"south": Vector2i(0, 1),
}

## The edge of the new map a leader should appear on, given the direction it left the old map from.[br]
## e.g. leaving through the East edge means entering the neighboring map from its West edge.
const OPPOSITE_DIRECTION: Dictionary = {
	"east": "west",
	"west": "east",
	"north": "south",
	"south": "north",
}

#region: --- Stages ---
## Waiting for the leader pawn to settle onto its tile
const STAGE_INIT: int = 0
## Idle, listening for tile clicks
const STAGE_IDLE: int = 1
## Leader pawn is walking to its destination
const STAGE_MOVING: int = 2
#endregion

#region: --- Props ---
## Camera resource for the exploration system
@export var camera: TacticsCameraResource = load("res://data/models/view/camera/tactics/camera.tres")
## Radius of the camera boundary
@export var camera_boundary_radius: float = 10.0
## UI control resource for the exploration system -- used to keep camera panning active
@export var ui_control: TacticsControlsResource = load("res://data/models/view/control/tactics/control.tres")
## Which spawn group the leader should appear on when this map is loaded directly (e.g. from a menu).[br]
## Ignored if [member initial_entry_direction] is set. Set externally (by data/main.gd) before this node enters the tree.
@export var initial_spawn_group: String = "spawn_default"
## Which edge of this map the leader is entering from, when loaded through a border transition.[br]
## Empty string means "not set -- fall back to [member initial_spawn_group] instead".
@export var initial_entry_direction: String = ""
## Normalised 0..1 fraction of where along the arrival edge the leader should be placed,
## carried over from the map it just left via [signal transition_requested]. 0 = the
## north/west end of the edge, 1 = the south/east end. Ignored when
## [member initial_entry_direction] is empty (direct/menu load uses spawn_default instead).
@export var initial_edge_fraction: float = 0.5
var initial_spawn_cell: Vector2i = Vector2i(-1, -1)
var input_locked: bool = false

## Reference to the TacticsArena node
var arena: TacticsArena
## Reference to the TacticsExplorer node
var explorer: TacticsExplorer
## Cached reference to the leader pawn
var leader: TacticsPawn
## Current stage of the exploration state machine
var stage: int = STAGE_INIT
## True once the leader has been placed at the entry tile
var _entry_placed: bool = false
## Counts how many times _init_explorer has been called since _ready.[br]
## When a level is loaded mid-physics-frame (via load_exploration_map called from
## _physics_process), the very first _physics_process call fires in the SAME frame as
## _ready -- BEFORE the physics engine runs the freshly-added tile raycasts. Raycasts
## return null at that point, making every tile look like a border tile. We skip the
## first call and do placement on the second, when raycasts are guaranteed valid.
var _init_calls: int = 0
## Reference to the persistent TacticsControls HUD node.
## Wired by data/main.gd after instantiation so clicks on any open UI panel
## (InventoryPanel, HUDBar, etc.) do not also trigger tile-click movement.
var hud: TacticsControls = null
const MOB_INFO_HOLD: float = 0.2
var _hold_elapsed: float = 0.0
var _hold_inspected: bool = false
var _inspected_mob: ExplorationWanderer = null
#endregion

#region: --- Processing ---
func _ready() -> void:
	if not ui_control:
		push_error("ExplorationLevel needs a ControlResource from /data/models/view/control/tactics/")
	if not camera:
		push_error("ExplorationLevel needs a CameraResource from /data/models/view/camera/tactics/")
	
	# Initialize node references
	arena = $TacticsArena
	explorer = $TacticsExplorer
	leader = explorer.get_leader()
	
	arena.configure_tiles() # Configure arena tiles
	
	# Update camera boundary radius if necessary
	if camera.boundary_radius != camera_boundary_radius:
		camera.boundary_radius = camera_boundary_radius
	_spawn_neighbor_previews()
	
	# NOTE: leader placement is NOT done here -- see _init_explorer().
	# Tile-neighbor RayCast3D nodes are freshly added to the scene tree during configure_tiles()
	# and won't cast until the first physics frame; calling _find_closest_border_tile() now
	# would see every tile as a border tile (all raycasts return null) and snap the leader
	# to the wrong position.


func _physics_process(delta: float) -> void:
	match stage:
		STAGE_INIT: _init_explorer() # Wait for the leader to be ready
		STAGE_IDLE: _handle_idle(delta) # Listen for clicks, pan the camera
		STAGE_MOVING: _handle_moving(delta) # Follow the leader while it walks
#endregion

#region: --- Methods ---
## Places the leader either at the best-matching tile on the entry edge (border transition)
## or at the group-marked spawn tile (direct/initial map load)
func _place_leader_on_entry() -> void:
	if initial_spawn_cell.x >= 0 and initial_spawn_cell.y >= 0:
		var cell_tile: TacticsTile = _find_tile_at_cell(initial_spawn_cell)
		if cell_tile:
			explorer.place_leader_at(cell_tile.global_position)
			return
		push_error("ExplorationLevel found no tile at cell %s" % initial_spawn_cell)
	
	if not initial_entry_direction.is_empty():
		var entry_tile: TacticsTile = _find_closest_border_tile(initial_entry_direction, initial_edge_fraction)
		if entry_tile:
			explorer.place_leader_at(entry_tile.global_position)
			return
		push_error("ExplorationLevel found no border tile for entry direction '%s'" % initial_entry_direction)
	
	var spawn_tile: TacticsTile = _find_tile_in_group(initial_spawn_group)
	if not spawn_tile:
		spawn_tile = _find_nearest_walkable_tile()
	if spawn_tile:
		explorer.place_leader_at(spawn_tile.global_position)
	else:
		push_error("ExplorationLevel found no tile in group '%s'" % initial_spawn_group)


## Waits for the leader pawn to settle onto its tile before accepting input.
## Also handles the deferred leader placement. We skip the very first call (which may
## fire before tile raycasts have had their first physics step) and do placement on the
## second call, when raycasts are guaranteed to have valid neighbor data.
func _init_explorer() -> void:
	_init_calls += 1
	if _init_calls < 2:
		return # First call may be in the same physics frame as _ready; raycasts not yet valid
	if not _entry_placed:
		_place_leader_on_entry() # Raycasts are now valid
		_entry_placed = true
		return # Give the pawn one physics frame to settle before checking is_configured
	if explorer.is_configured():
		camera.target = leader
		stage = STAGE_IDLE
		leader_ready.emit()


## Handles camera panning and tile-click movement while idle
## [param delta: Time elapsed since the last frame
func _handle_idle(delta: float) -> void:
	if input_locked:
		_clear_mob_preview()
		_hold_inspected = false
		return
	ui_control.move_camera(delta)
	if hud and leader:
		hud.update_stats_preview(leader)
	_update_mob_hold_preview(delta)
	if _is_handheld() or (hud and hud.is_mouse_hovering_ui_elem()):
		arena.mark_hover_tile(null)
		return
	arena.mark_hover_tile(_pick_tile_under_mouse())


func _is_handheld() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("ios") or OS.has_feature("android")


func _unhandled_input(event: InputEvent) -> void:
	if input_locked:
		return
	if stage != STAGE_IDLE:
		return
	if not (event is InputEventMouseButton):
		return
	var mouse: InputEventMouseButton = event
	if mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	if mouse.pressed:
		_hold_inspected = false
		return
	if _hold_inspected:
		_hold_inspected = false
		_clear_mob_preview()
		get_viewport().set_input_as_handled()
		return
	if TacticsCameraResource.is_pinching or TacticsCameraResource.is_dragging:
		return
	if not TacticsCameraResource.accept_pressed():
		return
	if hud and hud.is_mouse_hovering_ui_elem():
		return
	var hovered: TacticsTile = _pick_tile_under_mouse()
	if hovered == null:
		return
	get_viewport().set_input_as_handled()
	var npc: ExplorationWanderer = _get_npc_on_tile(hovered)
	if npc:
		_open_npc_dialogue_data(npc.npc_data)
		return
	_try_move_to(hovered)


func _open_npc_dialogue_data(data: Dictionary) -> void:
	if not hud:
		return
	if data.is_empty():
		return
	_connect_hud_dialogue()
	hud.open_npc_dialogue(data)


func _connect_hud_dialogue() -> void:
	if hud.npc_dialogue_finished.is_connected(_on_npc_dialogue_finished):
		return
	hud.npc_dialogue_finished.connect(_on_npc_dialogue_finished)


func _on_npc_dialogue_finished(data: Dictionary) -> void:
	if not bool(data.get("starts_combat", false)):
		return
	var roster: Array = []
	var raw: Variant = data.get("combat_roster", [])
	if raw is Array:
		for enemy_id: Variant in raw:
			roster.append(str(enemy_id))
	if roster.is_empty():
		return
	mob_encountered.emit(roster, "")


## Handles camera panning and follow while the leader is walking
## [param delta: Time elapsed since the last frame
func _handle_moving(delta: float) -> void:
	_clear_mob_preview()
	ui_control.move_camera(delta)
	camera.target = leader # Keep re-targeting so the camera tracks the whole walk, not just the first step
	
	if leader.res.pathfinding_tilestack.is_empty():
		arena.reset_all_tile_markers() # Clear the path preview
		stage = STAGE_IDLE
		if not _check_for_mob_encounter(): # Mob encounters take priority over border transitions
			_check_for_transition()


## Attempts to move the leader to the given tile, if it is reachable
## [param tile] The destination tile
func _try_move_to(tile: TacticsTile) -> void:
	var origin: TacticsTile = leader.get_tile()
	if origin == null:
		origin = _nearest_tile_to(leader.global_position)
	if origin == null:
		return
	if tile == origin:
		var mob: ExplorationWanderer = _get_mob_on_tile(tile)
		if mob:
			mob_encountered.emit(mob.roster, mob.mob_id)
		return
	
	arena.reset_all_tile_markers()
	arena.process_surrounding_tiles(origin, leader.stats.movement)
	if not tile.pf_root:
		_link_tiles_by_grid(origin, leader.stats.movement)
	if not tile.pf_root:
		return
	
	# Exploration is free-roam (not turn-based): set mp_current to a large value so
	# the per-tile MP decrement in movement.gd never stops the leader mid-path.
	# The actual reachable range is still controlled by process_surrounding_tiles above
	# (using stats.movement), so the leader can only click tiles within movement range anyway.
	leader.res.mp_current = 9999
	leader.res.pathfinding_tilestack = arena.get_pathfinding_tilestack(tile)
	camera.target = leader
	stage = STAGE_MOVING


## Checks if the leader is standing on a map-edge tile (no neighbor in some direction),
## and requests a map change if so. The leader's position is handed off as a reference so
## the new map can pick the best-matching tile along the entry edge.[br]
## Gap tiles (-1) also have no collision body, so any tile adjacent to a gap would also
## return false from has_neighbor_in_direction -- we guard against that by additionally
## verifying the tile sits on the actual map boundary in that direction before emitting.
func _check_for_transition() -> void:
	var current_tile: TacticsTile = leader.get_tile()
	if not current_tile:
		return
	
	var raycast: TacticsTileRaycast = current_tile.get_node("RayCasting")
	for direction: String in DIRECTION_DELTAS.keys():
		if not raycast.has_neighbor_in_direction(direction):
			if _is_on_map_border(current_tile, direction):
				var fraction: float = _compute_edge_fraction(direction, leader.global_position)
				transition_requested.emit(DIRECTION_DELTAS[direction], OPPOSITE_DIRECTION[direction], fraction)
				return


## Returns true only if the given tile sits on the true outer boundary of the map in the
## given direction. Used to distinguish a real map-edge (should trigger a transition) from
## a tile that is merely adjacent to a gap/pit mid-map (must NOT trigger a transition).[br]
## Works by recovering the tile's grid row/col from its world position using the same
## formula ProceduralTacticsArena uses to place tiles, then checking whether that
## row/col is at the map's outer edge in the queried direction.
## [param tile] The tile to test
## [param direction] One of "north", "south", "east", "west"
## [returns] Whether this tile is on the map's outer edge in that direction
func _is_on_map_border(tile: TacticsTile, direction: String) -> bool:
	var map_data: Variant = ExplorationMapLayouts.get_map_data(arena.map_coords)
	if map_data == null:
		return true  # Fallback: treat as border if map data is missing
	
	var rows: int = int(map_data.get("rows", 0))
	var cols: int = int(map_data.get("cols", 0))
	if rows == 0 or cols == 0:
		return true
	
	var half_width: float = (cols - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	var half_depth: float  = (rows - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	
	var tile_col: int = roundi((tile.global_position.x + half_width) / ExplorationMapLayouts.TILE_SIZE)
	var tile_row: int = roundi((tile.global_position.z + half_depth) / ExplorationMapLayouts.TILE_SIZE)
	
	match direction:
		"north": return tile_row == 0
		"south": return tile_row == rows - 1
		"west":  return tile_col == 0
		"east":  return tile_col == cols - 1
	
	return false


## Checks if the leader is standing on a mob's tile (tagged "mob_tile" by
## [ProceduralTacticsArena], see [method ProceduralTacticsArena._generate_tiles]), and
## requests combat if so.
## [returns] Whether a mob encounter was triggered (so the caller can skip the
## border-transition check this frame -- a tile is expected to be either a map edge or
## a mob tile, not both, but the mob check takes priority if it ever were)
func _check_for_mob_encounter() -> bool:
	var current_tile: TacticsTile = leader.get_tile()
	if not current_tile:
		return false
	var wanderer: ExplorationWanderer = _get_mob_on_tile(current_tile)
	if not wanderer:
		return false
	mob_encountered.emit(wanderer.roster, wanderer.mob_id)
	return true


func _get_mob_on_tile(tile: TacticsTile) -> ExplorationWanderer:
	var wanderer: ExplorationWanderer = _get_wanderer_on_tile(tile)
	if wanderer and wanderer.kind == ExplorationWanderer.Kind.MOB:
		return wanderer
	return null


func _get_npc_on_tile(tile: TacticsTile) -> ExplorationWanderer:
	var wanderer: ExplorationWanderer = _get_wanderer_on_tile(tile)
	if wanderer and wanderer.kind == ExplorationWanderer.Kind.NPC:
		return wanderer
	return null


func _get_wanderer_on_tile(tile: TacticsTile) -> ExplorationWanderer:
	if arena is ProceduralTacticsArena:
		return (arena as ProceduralTacticsArena).get_wanderer_on_tile(tile)
	return null


func _update_mob_hold_preview(delta: float) -> void:
	var holding: bool = TacticsCameraResource.lmb_held and not TacticsCameraResource.is_dragging and not TacticsCameraResource.is_pinching
	if not holding:
		_hold_elapsed = 0.0
		_clear_mob_preview()
		return
	if hud and hud.is_mouse_hovering_ui_elem():
		_hold_elapsed = 0.0
		_clear_mob_preview()
		_hold_inspected = false
		return
	_hold_elapsed += delta
	if _hold_elapsed < MOB_INFO_HOLD:
		return
	var mob: ExplorationWanderer = _get_mob_at_pointer()
	if mob == null:
		if _inspected_mob:
			_clear_mob_preview()
		return
	if _inspected_mob != mob:
		_clear_mob_preview()
		_inspected_mob = mob
		mob.set_info_visible(true)
	_hold_inspected = true


func _get_mob_at_pointer() -> ExplorationWanderer:
	var tile: TacticsTile = _pick_tile_under_mouse()
	var on_tile: ExplorationWanderer = _get_mob_on_tile(tile)
	if on_tile:
		return on_tile
	return _nearest_mob_on_screen(get_viewport().get_mouse_position(), 56.0)


func _nearest_mob_on_screen(screen: Vector2, max_px: float) -> ExplorationWanderer:
	if not (arena is ProceduralTacticsArena):
		return null
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
		return null
	var best: ExplorationWanderer = null
	var best_d: float = max_px
	for wanderer: ExplorationWanderer in (arena as ProceduralTacticsArena).wanderers:
		if wanderer.kind != ExplorationWanderer.Kind.MOB:
			continue
		var pos: Vector2 = cam.unproject_position(wanderer.global_position + Vector3(0.0, 0.5, 0.0))
		var dist: float = pos.distance_to(screen)
		if dist < best_d:
			best_d = dist
			best = wanderer
	return best


func _clear_mob_preview() -> void:
	if is_instance_valid(_inspected_mob):
		_inspected_mob.set_info_visible(false)
	_inspected_mob = null


## Finds the tile belonging to the given group
## [param group] The group name to search for
## [returns] The first matching tile, or null if none found
func _find_tile_in_group(group: String) -> TacticsTile:
	for tile: TacticsTile in arena.get_node("Tiles").get_children():
		if tile.is_in_group(group):
			return tile
	return null


func get_leader_cell() -> Vector2i:
	if leader:
		var tile: TacticsTile = leader.get_tile()
		if tile:
			return _world_to_cell(tile)
	return initial_spawn_cell


func _find_tile_at_cell(cell: Vector2i) -> TacticsTile:
	for tile: TacticsTile in arena.get_node("Tiles").get_children():
		if tile.has_meta("map_cell") and tile.get_meta("map_cell") == cell:
			return tile
	return null


func _find_nearest_walkable_tile() -> TacticsTile:
	var best_tile: TacticsTile = null
	var best_dist: float = INF
	for tile: TacticsTile in arena.get_node("Tiles").get_children():
		var dist: float = Vector2(tile.global_position.x, tile.global_position.z).length_squared()
		if dist < best_dist:
			best_dist = dist
			best_tile = tile
	return best_tile


## Computes where along the exit edge the leader is standing, as a normalised 0..1
## fraction. This fraction is map-size independent and is carried to the next map so it
## can place the leader at the corresponding position on its arrival edge.[br]
## East/West edges run along Z: fraction = (pos.z + half_depth) / ((rows-1) * TILE_SIZE)[br]
## North/South edges run along X: fraction = (pos.x + half_width) / ((cols-1) * TILE_SIZE)[br]
## 0 = north/west end of the edge, 1 = south/east end. Clamped to [0, 1].
## [param direction] The direction the leader is exiting toward
## [param world_pos] The leader's current world position
## [returns] Normalised edge fraction in [0.0, 1.0]
func _compute_edge_fraction(direction: String, world_pos: Vector3) -> float:
	var map_data: Variant = ExplorationMapLayouts.get_map_data(arena.map_coords)
	if map_data == null:
		return 0.5
	var rows: int = int(map_data.get("rows", 0))
	var cols: int = int(map_data.get("cols", 0))
	if rows <= 1 or cols <= 1:
		return 0.5
	var half_width: float = (cols - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	var half_depth: float  = (rows - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	var fraction: float
	if direction == "east" or direction == "west":
		fraction = (world_pos.z + half_depth) / ((rows - 1) * ExplorationMapLayouts.TILE_SIZE)
	else:
		fraction = (world_pos.x + half_width) / ((cols - 1) * ExplorationMapLayouts.TILE_SIZE)
	return clampf(fraction, 0.0, 1.0)


## Finds the border tile on the arrival edge whose position is closest to the given
## normalised edge fraction.[br]
## The fraction (0..1) is denormalised into this map's world coordinate space along the
## arrival edge axis, then the walkable border tile nearest to that target coordinate is
## returned. This is robust to any map size and any gap layout on either side of the
## transition -- the fraction carries "how far along the shared edge" the crossing
## happened, independently of either map's world-space dimensions.
## [param direction] The arrival edge (the entry direction on this map)
## [param edge_fraction] Normalised 0..1 fraction from the departing map
## [returns] The closest matching border tile, or null if this map has no edge in that direction
func _find_closest_border_tile(direction: String, edge_fraction: float) -> TacticsTile:
	var map_data: Variant = ExplorationMapLayouts.get_map_data(arena.map_coords)
	if map_data == null:
		return null
	var rows: int = int(map_data.get("rows", 0))
	var cols: int = int(map_data.get("cols", 0))
	if rows == 0 or cols == 0:
		return null
	var half_width: float = (cols - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	var half_depth: float  = (rows - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0

	# Denormalise: convert the fraction into a target world coordinate on this map's edge
	var target: float
	if direction == "east" or direction == "west":
		# Arrival edge runs along Z
		target = -half_depth + edge_fraction * (rows - 1) * ExplorationMapLayouts.TILE_SIZE
	else:
		# Arrival edge runs along X
		target = -half_width + edge_fraction * (cols - 1) * ExplorationMapLayouts.TILE_SIZE

	var best_tile: TacticsTile = null
	var best_dist: float = INF

	for tile: TacticsTile in arena.get_node("Tiles").get_children():
		var raycast: TacticsTileRaycast = tile.get_node("RayCasting")
		if not raycast.has_neighbor_in_direction(direction):
			# Guard: skip interior gap-adjacent tiles — only true map-border tiles are
			# valid arrival candidates. Same problem as _check_for_transition had.
			if not _is_on_map_border(tile, direction):
				continue
			var coord: float
			if direction == "east" or direction == "west":
				coord = tile.global_position.z
			else:
				coord = tile.global_position.x
			var dist: float = abs(coord - target)
			if dist < best_dist:
				best_dist = dist
				best_tile = tile

	return best_tile


## Raycasts from the mouse position to find a tile (collision mask 1 = tiles)
## [returns] The tile under the mouse cursor, or null
func _pick_tile_under_mouse() -> TacticsTile:
	var viewport: Viewport = get_viewport()
	var cam: Camera3D = viewport.get_camera_3d()
	if not cam:
		return null
	var mouse_pos: Vector2 = viewport.get_mouse_position()
	var from: Vector3 = cam.project_ray_origin(mouse_pos)
	var dir: Vector3 = cam.project_ray_normal(mouse_pos)
	var hit: TacticsTile = _raycast_tile(from, dir)
	if hit:
		return hit
	return _pick_tile_from_ray(from, dir)


func _raycast_tile(from: Vector3, dir: Vector3) -> TacticsTile:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	var to: Vector3 = from + dir * 10_000.0
	for _i: int in range(12):
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
		var result: Dictionary = space.intersect_ray(query)
		if result.is_empty():
			return null
		var collider: Variant = result.get("collider")
		if collider is TacticsTile:
			return collider as TacticsTile
		if collider is CollisionObject3D:
			exclude.append((collider as CollisionObject3D).get_rid())
		else:
			return null
	return null


func _pick_tile_from_ray(from: Vector3, dir: Vector3) -> TacticsTile:
	if not arena:
		return null
	var tiles_node: Node = arena.get_node_or_null("Tiles")
	if tiles_node == null:
		return null
	var half: Vector3 = Vector3(0.5, 4.0, 0.5)
	var best: TacticsTile = null
	var best_t: float = INF
	var nearest: TacticsTile = null
	var nearest_d: float = INF
	for child: Node in tiles_node.get_children():
		var tile: TacticsTile = child as TacticsTile
		if tile == null:
			continue
		var center: Vector3 = tile.global_position + Vector3(0.0, -3.8, 0.0)
		var t: float = _ray_aabb_t(from, dir, center, half)
		if t < best_t:
			best_t = t
			best = tile
		var to_tile: Vector3 = tile.global_position - from
		var along: float = to_tile.dot(dir)
		if along < 0.0:
			continue
		var d: float = (from + dir * along).distance_to(tile.global_position)
		if d < nearest_d:
			nearest_d = d
			nearest = tile
	if best:
		return best
	return nearest


func _ray_aabb_t(from: Vector3, dir: Vector3, center: Vector3, half: Vector3) -> float:
	var tmin: float = 0.0
	var tmax: float = 10000.0
	for axis: int in range(3):
		var d: float = dir[axis]
		var delta: float = center[axis] - from[axis]
		if absf(d) < 0.000001:
			if absf(delta) > half[axis]:
				return INF
			continue
		var t1: float = (delta - half[axis]) / d
		var t2: float = (delta + half[axis]) / d
		if t1 > t2:
			var swap: float = t1
			t1 = t2
			t2 = swap
		tmin = maxf(tmin, t1)
		tmax = minf(tmax, t2)
		if tmin > tmax:
			return INF
	if tmin >= 0.0:
		return tmin
	if tmax >= 0.0:
		return 0.0
	return INF


func _world_to_cell(tile: TacticsTile) -> Vector2i:
	var map_data: Variant = ExplorationMapLayouts.get_map_data(arena.map_coords)
	if map_data == null:
		return Vector2i.ZERO
	var rows: int = int(map_data.get("rows", 0))
	var cols: int = int(map_data.get("cols", 0))
	var half_width: float = (cols - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	var half_depth: float = (rows - 1) * ExplorationMapLayouts.TILE_SIZE / 2.0
	return Vector2i(
		roundi((tile.global_position.z + half_depth) / ExplorationMapLayouts.TILE_SIZE),
		roundi((tile.global_position.x + half_width) / ExplorationMapLayouts.TILE_SIZE)
	)


func _nearest_tile_to(world_pos: Vector3) -> TacticsTile:
	var tiles_node: Node = arena.get_node_or_null("Tiles")
	if tiles_node == null:
		return null
	var best: TacticsTile = null
	var best_d: float = INF
	for child: Node in tiles_node.get_children():
		var tile: TacticsTile = child as TacticsTile
		if tile == null:
			continue
		var d: float = tile.global_position.distance_squared_to(world_pos)
		if d < best_d:
			best_d = d
			best = tile
	return best


func _link_tiles_by_grid(origin: TacticsTile, jump: float) -> void:
	var tiles_node: Node = arena.get_node_or_null("Tiles")
	if tiles_node == null:
		return
	var by_cell: Dictionary = {}
	for child: Node in tiles_node.get_children():
		var tile: TacticsTile = child as TacticsTile
		if tile:
			by_cell[_world_to_cell(tile)] = tile
	var queue: Array[TacticsTile] = [origin]
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var curr: TacticsTile = queue.pop_front()
		var cell: Vector2i = _world_to_cell(curr)
		for offset: Vector2i in dirs:
			var ncell: Vector2i = cell + offset
			if not by_cell.has(ncell):
				continue
			var neighbor: TacticsTile = by_cell[ncell]
			if neighbor.pf_root or neighbor == origin:
				continue
			if absf(neighbor.global_position.y - curr.global_position.y) > jump:
				continue
			if curr.blocks_edge_to(neighbor):
				continue
			neighbor.pf_root = curr
			neighbor.pf_distance = curr.pf_distance + 1
			queue.append(neighbor)


func _spawn_neighbor_previews() -> void:
	if not arena is ProceduralTacticsArena:
		return
	var proc: ProceduralTacticsArena = arena as ProceduralTacticsArena
	var origin_half: Vector2 = ExplorationMapLayouts.get_half_extent(proc.map_coords)
	if origin_half == Vector2.ZERO:
		return
	camera.boundary_radius = maxf(origin_half.x, origin_half.y) + 8.0
	proc.spawn_neighbor_previews(self)
#endregion
