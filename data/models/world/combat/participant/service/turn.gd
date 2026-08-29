class_name TacticsParticipantTurnService
extends RefCounted
## Service class for handling turn-related actions
## 
## Parent: [TacticsParticipantService]

## Resource containing participant data and configurations
var res: TacticsParticipantResource
## Resource for camera-related data and configurations
var camera: TacticsCameraResource
## Resource for control-related data and configurations
var controls: TacticsControlsResource


## Initializes the TacticsParticipantTurnService
##
## @param _res: The TacticsParticipantResource to use
## @param _camera: The TacticsCameraResource to use
## @param _controls: The TacticsControlsResource to use
func _init(_res: TacticsParticipantResource, _camera: TacticsCameraResource, _controls: TacticsControlsResource) -> void:
	res = _res
	camera = _camera
	controls = _controls


## Handles the player's turn
##
## @param delta: Time elapsed since the last frame
## @param player: The TacticsPlayer node
## @param participant: The TacticsParticipant node
func handle_player_turn(delta: float, player: TacticsPlayer, participant: TacticsParticipant) -> void:
	if res.turn_just_started:
		camera.target = player.get_children().front()
		res.turn_just_started = false
		# Deliberately stop here for this one frame -- don't process pawn-selection input
		# yet. This guarantees at least one full frame gap between "the player's turn just
		# started" and "start reading clicks", so a stray click made near the end of the
		# opponent's turn (its single-frame "just pressed" state) can never land on this
		# exact transition frame and get silently interpreted as selecting a pawn the
		# player never actually clicked on this turn.
		return
	
	controls.move_camera(delta)
	# Show the action menu whenever we're in a stage where the player needs to make a choice.
	# STAGE_SHOW_MOVEMENTS (2) is now unreachable (merged into STAGE_SHOW_ACTIONS) but kept
	# harmlessly in the list for safety.
	controls.set_actions_menu_visibility(res.stage in [res.STAGE_SHOW_ACTIONS, res.STAGE_SHOW_MOVEMENTS, res.STAGE_SELECT_LOCATION, res.STAGE_DISPLAY_TARGETS, res.STAGE_SELECT_ATTACK_TARGET], res.curr_pawn)
	# Baseline stats-panel update: shows the selected pawn's live stats every frame.
	# Hover overrides (in selection.gd) emit a second update in the same frame that wins
	# because it fires after this one in the call chain.
	controls.update_stats_preview(res.curr_pawn)
	
	match res.stage:
		res.STAGE_SELECT_PAWN: controls.select_pawn(player)
		res.STAGE_SHOW_ACTIONS: player.show_available_pawn_actions()
		res.STAGE_SHOW_MOVEMENTS: player.show_available_movements()
		res.STAGE_SELECT_LOCATION: controls.select_new_location()
		res.STAGE_MOVE_PAWN: player.move_pawn()
		res.STAGE_DISPLAY_TARGETS: player.display_attackable_targets()
		res.STAGE_SELECT_ATTACK_TARGET: controls.select_pawn_to_attack()
		res.STAGE_ATTACK: participant.serv.combat_service.attack_pawn(delta, true)


## Handles the opponent's turn
##
## @param delta: Time elapsed since the last frame
## @param opponent: The TacticsOpponent node
## @param participant: The TacticsParticipant node
func handle_opponent_turn(delta: float, opponent: TacticsOpponent, participant: TacticsParticipant) -> void:
	res.targets = participant.get_node("%TacticsPlayer")
	if res.stage > 4:
		res.stage = 0
		DebugLog.debug_nospam("turn_stage", res.stage)
	var moving: bool = res.stage == res.STAGE_SHOW_MOVEMENTS
	if res.ai_pause > 0.0 and not moving:
		res.ai_pause -= delta
		controls.set_actions_menu_visibility(false, res.curr_pawn)
		controls.update_stats_preview(res.curr_pawn)
		if is_instance_valid(res.curr_pawn) and res.stage in [
				res.STAGE_SELECT_PAWN, res.STAGE_SHOW_ACTIONS, res.STAGE_SHOW_MOVEMENTS]:
			camera.target = res.curr_pawn
		return
	match res.stage:
		res.STAGE_SELECT_PAWN: opponent.choose_pawn()
		res.STAGE_SHOW_ACTIONS: opponent.chase_nearest_enemy()
		res.STAGE_SHOW_MOVEMENTS: opponent.is_pawn_done_moving()
		res.STAGE_SELECT_LOCATION: opponent.choose_pawn_to_attack()
		res.STAGE_MOVE_PAWN: participant.serv.combat_service.attack_pawn(delta, false)
	controls.set_actions_menu_visibility(false, res.curr_pawn)
	controls.update_stats_preview(res.curr_pawn)
	if is_instance_valid(res.curr_pawn) and res.stage in [
			res.STAGE_SELECT_PAWN, res.STAGE_SHOW_ACTIONS, res.STAGE_SHOW_MOVEMENTS]:
		camera.target = res.curr_pawn


## Checks if the participant can perform an action
##
## @param parent: The parent node of the participant
## @return: Whether the participant can act
func can_act(parent: Node3D) -> bool:
	for p: TacticsPawn in parent.get_children():
		if p.can_act():
			return true
	return false


## Resets the participant's turn
##
## @param parent: The parent node of the participant
func reset_turn(parent: Node3D) -> void:
	res.turn_just_started = true
	# Defensive cleanup -- res.stage/curr_pawn are normally already left at
	# STAGE_SELECT_PAWN/null by combat.gd's attack_pawn() once the last pawn to act
	# finishes, but nothing enforced that here, so a leftover reference could in theory
	# persist across the turn boundary. Not the primary fix for the "stray extra turn"
	# bug (see handle_player_turn's early-return above), but cheap insurance against any
	# other stale-state path.
	res.stage = res.STAGE_SELECT_PAWN
	res.curr_pawn = null
	res.ai_pause = 0.0
	for p: TacticsPawn in parent.get_children():
		p.reset_turn()


## Skips the participant's turn
##
## @param player: The TacticsPlayer node
func skip_turn(player: TacticsPlayer) -> void:
	for pawn: TacticsPawn in player.get_children():
		pawn.end_pawn_turn()
	res.stage = res.STAGE_SELECT_PAWN
