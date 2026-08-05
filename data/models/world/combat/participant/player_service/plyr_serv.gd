class_name TacticsPlayerService
extends RefCounted
## Service class for TacticsPlayer

## Resource containing participant data and configurations
var res: TacticsParticipantResource
## Resource for camera-related data and configurations
var camera: TacticsCameraResource
## Resource for control-related data and configurations
var controls: TacticsControlsResource
## Reference to the TacticsArena node
var arena: TacticsArena


## Initializes the TacticsPlayerService
##
## @param _res: The TacticsParticipantResource to use
## @param _camera: The TacticsCameraResource to use
## @param _controls: The TacticsControlsResource to use
## @param _arena: The TacticsArena node to use
func _init(_res: TacticsParticipantResource, _camera: TacticsCameraResource, _controls: TacticsControlsResource, _arena: TacticsArena) -> void:
	res = _res
	camera = _camera
	controls = _controls
	arena = _arena


## Toggles the display of enemy pawn stats
##
## @param opponent_node: The opponent's node containing enemy pawns
func toggle_enemy_stats(opponent_node: Node) -> void:
	var enemy_pawns: Array = opponent_node.get_children()
	
	if res.display_opponent_stats:
		for p: TacticsPawn in enemy_pawns:
			p.res.pawn_hud_enabled = true
			p.show_pawn_stats(true)
	else:
		for p: TacticsPawn in enemy_pawns:
			if p.res.pawn_hud_enabled == true:
				p.show_pawn_stats(false)
				p.res.pawn_hud_enabled = false


## Checks if all player pawns are properly configured
##
## @param player: The TacticsPlayer node to check
## @return: Whether all pawns are configured
func is_pawn_configured(player: TacticsPlayer) -> bool:
	for pawn: TacticsPawn in player.get_children():
		if pawn is TacticsPawn:
			if not pawn.center():
				return false
	return true


## Displays available actions for the current pawn and immediately highlights
## reachable movement tiles if the pawn can still move.[br]
## Uses the pawn's remaining [member TacticsPawnResource.mp_current] as the
## movement range so tiles already stepped this turn are no longer reachable.
func show_available_pawn_actions() -> void:
	controls.set_actions_menu_visibility(true, res.curr_pawn)
	arena.reset_all_tile_markers()
	
	var p: TacticsPawn = res.curr_pawn
	if not p:
		return
	
	if p.can_pawn_move():
		# Highlight reachable tiles based on remaining MP (not full stats.movement)
		camera.target = p
		arena.process_surrounding_tiles(p.get_tile(), p.res.mp_current, p.get_parent().get_children())
		arena.mark_reachable_tiles(p.get_tile(), p.res.mp_current)
		res.stage = res.STAGE_SELECT_LOCATION
	else:
		# No MP left (or turn ended) -- just highlight pawn's tile as a hint
		arena.mark_hover_tile(p.get_tile())


## Displays attackable targets for the current pawn
func display_attackable_targets() -> void:
	arena.reset_all_tile_markers()
	var p: TacticsPawn = res.curr_pawn
	if not p:
		return
	
	res.display_opponent_stats = true
	
	camera.target = p
	arena.process_surrounding_tiles(p.get_tile(), float(p.stats.attack_range))
	arena.mark_attackable_tiles(p.get_tile(), float(p.stats.attack_range))
	res.stage = res.STAGE_SELECT_ATTACK_TARGET


## Initiates the movement of the current pawn
func move_pawn() -> void:
	var p: TacticsPawn = res.curr_pawn
	controls.set_actions_menu_visibility(false, p)
	if p.res.pathfinding_tilestack.is_empty():
		# Always return to action menu for the player -- turn never ends automatically
		res.stage = res.STAGE_SHOW_ACTIONS
