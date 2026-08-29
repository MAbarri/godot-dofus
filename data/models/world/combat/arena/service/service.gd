class_name TacticsArenaService
extends RefCounted
## Service class for TacticsArena

## The service we inject into every tile
const TILE_SERVICE = preload("res://data/models/world/combat/arena/tile_service/service.gd")

var res: TacticsArenaResource
var _occupancy_tiles: Array[TacticsTile] = []


## Initialize the service with a TacticsArenaResource
## [param _res] The TacticsArenaResource to use
func _init(_res: TacticsArenaResource) -> void:
	res = _res


## Set up the arena by connecting signals
## [param arena] The TacticsArena to set up
func setup(arena: TacticsArena) -> void:
	if not res:
		push_error("TacticsArena needs an ArenaResource from /data/models/world/combat/arena/")
	else:
		res.connect("called_reset_all_tile_markers", arena.reset_all_tile_markers)
		res.connect("called_get_pathfinding_tilestack", arena.get_pathfinding_tilestack)
		res.connect("called_mark_hover_tile", arena.mark_hover_tile)
		res.connect("called_mark_aoe_preview", arena.mark_aoe_preview)


## Reset markers for all tiles in the arena
## [param arena] The TacticsArena containing the tiles
func reset_all_tile_markers(arena: TacticsArena) -> void:
	for _t: TacticsTile in arena.get_node("Tiles").get_children():
		_t.reset_markers()


## Configure tiles in the arena
## [param arena] The TacticsArena to configure
func configure_tiles(arena: TacticsArena) -> void:
	arena.get_node("Tiles").visible = true
	var _tiles: Node3D = arena.get_node("Tiles")
	TILE_SERVICE.tiles_into_staticbodies(_tiles)


## Process tiles surrounding a root tile
## [param root_tile] The starting tile
## [param height] The height to consider for neighbors
## [param allies_on_map] Array of allied pawns on the map
func process_surrounding_tiles(root_tile: TacticsTile, height: float, allies_on_map: Array = []) -> void:
	var _tiles_process_q: Array = [root_tile]
	
	while not _tiles_process_q.is_empty():
		var _curr_tile: TacticsTile = _tiles_process_q.pop_front()
		
		var _add_to_tiles_list: Callable = func _add(_neighbor: TacticsTile) -> void:
			_neighbor.pf_root = _curr_tile
			_neighbor.pf_distance = _curr_tile.pf_distance + 1
			_tiles_process_q.push_back(_neighbor)
		
		for _neighbor: TacticsTile in _curr_tile.get_neighbors(height):
			if not _neighbor.pf_root and _neighbor != root_tile:
				if not _neighbor.is_taken():
					_add_to_tiles_list.call(_neighbor)
				elif not (allies_on_map.size() > 0):
					if not (_neighbor.get_tile_occupier() in allies_on_map):
						_add_to_tiles_list.call(_neighbor)


## Get the pathfinding tilestack to a target tile
## [param to] The target tile
## [returns] Array of global positions forming the path
func get_pathfinding_tilestack(to: TacticsTile) -> Array:
	var _path_tiles_stack: Array = []
	
	# Walk backward from destination to origin via pf_root links.
	# Stop BEFORE the origin tile (pf_root == null) so the pawn's own
	# starting position is never pushed onto the stack -- that would silently
	# burn 1 MP for a zero-length "step" and leave the pawn one tile short.
	while to and to.pf_root:
		to.hover = true
		_path_tiles_stack.push_front(to.global_position)
		to = to.pf_root
		
	res.path_tiles_stack = _path_tiles_stack
	return _path_tiles_stack


## Get the nearest tile adjacent to a target pawn
## [param pawn] The pawn seeking a target
## [param target_pawns] Array of potential target pawns
## [returns] The nearest adjacent tile or the pawn's current tile if no target found
func get_nearest_target_adjacent_tile(pawn: TacticsPawn, target_pawns: Array) -> TacticsTile:
	var _nearest_target: Node3D = null
	
	for _p: TacticsPawn in target_pawns:
		if _p.stats.curr_health <= 0: continue
		for _n: TacticsTile in _p.get_tile().get_neighbors(float(TacticsConfig.pawn["max_climb_height"])):
			if not _nearest_target or _n.pf_distance < _nearest_target.pf_distance:
				if _n.pf_distance > 0 and not _n.is_taken():
					_nearest_target = _n
	
	while _nearest_target and not _nearest_target.reachable: 
		_nearest_target = _nearest_target.pf_root
	
	if _nearest_target:
		return _nearest_target 
	else:
		DebugLog.debug_nospam("nearest_target", pawn)
		return pawn.get_tile()


## Get the weakest attackable pawn from an array of pawns
## [param pawn_arr] Array of pawns to evaluate
## [returns] The weakest attackable pawn or null if none found
func get_weakest_attackable_pawn(pawn_arr: Array) -> TacticsPawn:
	var _weakest: TacticsPawn = null
	
	for _p: TacticsPawn in pawn_arr:
		if not _weakest or _p.stats.curr_health < _weakest.stats.curr_health:
			if _p.stats.curr_health > 0 and _p.get_tile().attackable:
				_weakest = _p
	
	return _weakest


## Mark a tile as hovered and unmark others
## [param arena] The TacticsArena containing the tiles
## [param tile] The tile to mark as hovered
func mark_hover_tile(arena: TacticsArena, tile: TacticsTile) -> void:
	for _t: TacticsTile in arena.get_node("Tiles").get_children():
		_t.hover = false
		_t.aoe_preview = false
	
	if tile:
		tile.hover = true


func mark_aoe_preview(arena: TacticsArena, origin: TacticsTile, caster: TacticsPawn, spell: SpellResource) -> void:
	for _t: TacticsTile in arena.get_node("Tiles").get_children():
		_t.aoe_preview = false
	if origin == null or caster == null or spell == null:
		return
	if spell.shape == SpellShape.Type.SINGLE:
		return
	if not origin.attackable:
		return
	var tile_by_cell: Dictionary = {}
	for _t: TacticsTile in arena.get_node("Tiles").get_children():
		tile_by_cell[SpellResolver.cell_of(_t)] = _t
	for cell: Vector2i in SpellResolver.affected_cells(caster, origin, spell):
		if tile_by_cell.has(cell):
			(tile_by_cell[cell] as TacticsTile).aoe_preview = true


## Mark reachable tiles within a certain distance from a root tile
## [param arena] The TacticsArena containing the tiles
## Mark reachable tiles within a certain distance from a root tile.
## The root tile itself is intentionally excluded: its pf_distance is 0, so
## _has_dist is false, and the character is already standing on it.
## Clicking it would waste 1 MP for a zero-length move.
## [param arena] The TacticsArena containing the tiles
## [param root] The starting tile
## [param distance] The maximum distance to consider
func mark_reachable_tiles(arena: TacticsArena, root: TacticsTile, distance: float) -> void:
	for _t: TacticsTile in arena.get_node("Tiles").get_children():
		var _has_dist: bool = _t.pf_distance > 0
		var _reachable: bool = _t.pf_distance <= distance
		var _not_taken: bool = not _t.is_taken()
		
		_t.reachable = _has_dist and _reachable and _not_taken


## Mark attackable tiles within a certain distance from a root tile
## [param arena] The TacticsArena containing the tiles
## [param root] The starting tile
## [param distance] The maximum attack distance
func mark_attackable_tiles(arena: TacticsArena, root: TacticsTile, distance: float) -> void:
	for _t: TacticsTile in arena.get_node("Tiles").get_children():
		var _has_dist: bool = _t.pf_distance > 0
		var _reachable: bool = _t.pf_distance <= distance
		var _is_root: bool = _t == root
		
		_t.attackable = _has_dist and _reachable or _is_root


## Marks valid spell-target tiles, respecting min_range, max_range, and target_type.
## Requires [method process_surrounding_tiles] to have already populated pf_distance.
## [param arena] The TacticsArena
## [param caster_tile] The tile the caster is standing on
## [param action] The SpellResource or ItemResource being used (both share min_range/max_range/target_type)
## [param caster_pawn] Used for faction checks (null = skip faction check)
func mark_spell_targets(arena: TacticsArena, caster_tile: TacticsTile, action: Resource, caster_pawn: TacticsPawn = null) -> void:
	var min_r: float = float(action.min_range)
	var max_r: float = float(SpellResolver.action_max_range(action, caster_pawn) if caster_pawn else action.max_range)
	
	for _t: TacticsTile in arena.get_node("Tiles").get_children():
		# Self-only spells: only the caster's own tile
		if action.target_type == SpellResource.TargetType.SELF_ONLY:
			_t.attackable = _t == caster_tile
			continue
		
		# Distance check (BFS hops)
		var dist: float = _t.pf_distance
		var is_root: bool = _t == caster_tile
		
		var dist_ok: bool
		if is_root:
			dist_ok = min_r == 0
		else:
			dist_ok = dist >= min_r and dist <= max_r
		
		if not dist_ok:
			_t.attackable = false
			continue
		
		# Mark ALL tiles in range as attackable for visual display (shows the range
		# as a coloured area).  The faction/occupier check happens at click-time in
		# select_pawn_to_attack(), so the player can see where they could cast even
		# if no valid target currently stands on a tile.
		_t.attackable = true


## Returns the best target pawn for [param spell] cast by [param caster] among [param candidate_pawns].
## For damage spells: returns the lowest-HP alive pawn within range.
## For heal/shield spells: returns the most-hurt (lowest HP%) alive pawn within range.
func get_best_spell_target(spell: SpellResource, caster: TacticsPawn, candidate_pawns: Array) -> TacticsPawn:
	var best: TacticsPawn = null
	for p: TacticsPawn in candidate_pawns:
		if not p.is_alive():
			continue
		var tile: TacticsTile = p.get_tile()
		if not tile or not tile.attackable:
			continue
		if best == null:
			best = p
			continue
		if spell.has_kind(SpellEffect.Kind.DAMAGE) or spell.has_kind(SpellEffect.Kind.POISON):
			if p.stats.curr_health < best.stats.curr_health:
				best = p
		elif spell.has_kind(SpellEffect.Kind.CONVERT):
			if p.stats.curr_health > best.stats.curr_health:
				best = p
		elif spell.has_kind(SpellEffect.Kind.HEAL) or spell.has_kind(SpellEffect.Kind.SHIELD):
			var p_ratio: float = float(p.stats.curr_health) / float(p.stats.max_health)
			var best_ratio: float = float(best.stats.curr_health) / float(best.stats.max_health)
			if p_ratio < best_ratio:
				best = p
	return best


func get_best_spell_origin(
		arena: TacticsArena,
		spell: SpellResource,
		caster: TacticsPawn,
		candidates: Array
	) -> TacticsTile:
	var best: TacticsTile = null
	var best_score: int = 0
	for _t: TacticsTile in arena.get_node("Tiles").get_children():
		if not _t.attackable:
			continue
		var score: int = SpellResolver.count_affected(caster, _t, spell, candidates)
		if score > best_score:
			best_score = score
			best = _t
	return best


func refresh_occupancy_outlines(arena: TacticsArena, player_node: Node, opponent_node: Node) -> void:
	for tile: TacticsTile in _occupancy_tiles:
		if is_instance_valid(tile):
			tile.occupancy = TacticsTile.Occupancy.NONE
	_occupancy_tiles.clear()
	_mark_occupancy(player_node, TacticsTile.Occupancy.ALLY)
	_mark_occupancy(opponent_node, TacticsTile.Occupancy.ENEMY)


func _mark_occupancy(parent: Node, kind: TacticsTile.Occupancy) -> void:
	if parent == null:
		return
	for child: Node in parent.get_children():
		var pawn: TacticsPawn = child as TacticsPawn
		if pawn == null or not pawn.is_alive():
			continue
		var tile: TacticsTile = pawn.get_tile()
		if tile == null:
			continue
		tile.occupancy = kind
		_occupancy_tiles.append(tile)
