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


## Displays available spell/item targets for the selected action.[br]
## Reads [member TacticsParticipantResource.selected_spell] first; if null, reads
## [member TacticsParticipantResource.selected_item] instead (both share the same
## [code]target_type[/code], [code]min_range[/code], and [code]max_range[/code] fields).
func display_attackable_targets() -> void:
	arena.reset_all_tile_markers()
	var p: TacticsPawn = res.curr_pawn
	# Resolve the active action: spell takes priority, then item
	var action: Resource = res.selected_spell if res.selected_spell else res.selected_item
	if not p or not action:
		return
	
	camera.target = p
	
	if action.target_type == SpellResource.TargetType.SELF_ONLY:
		# Self-only: only the caster's tile is valid -- no BFS needed
		p.get_tile().attackable = true
		res.stage = res.STAGE_SELECT_ATTACK_TARGET
		return
	
	# BFS up to max_range, then mark tiles within [min_range, max_range] as attackable
	arena.process_surrounding_tiles(p.get_tile(), float(SpellResolver.action_max_range(action, p)))
	arena.mark_spell_targets(p.get_tile(), action, p)
	res.stage = res.STAGE_SELECT_ATTACK_TARGET


## Initiates the movement of the current pawn
func move_pawn() -> void:
	var p: TacticsPawn = res.curr_pawn
	controls.set_actions_menu_visibility(false, p)
	if p.res.pathfinding_tilestack.is_empty():
		# Always return to action menu for the player -- turn never ends automatically
		res.stage = res.STAGE_SHOW_ACTIONS
