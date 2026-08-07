class_name TacticsOpponentService
extends RefCounted
## Service class for TacticsOpponent

## Resource containing participant data and configurations
var res: TacticsParticipantResource
## Resource for camera-related data and configurations
var camera: TacticsCameraResource
## Resource for control-related data and configurations
var controls: TacticsControlsResource
## Reference to the TacticsArena node
var arena: TacticsArena


## Initializes the TacticsOpponentService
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


## Checks if all opponent pawns are properly configured
##
## @param opponent: The TacticsOpponent node to check
## @return: Whether all pawns are configured
func is_pawn_configured(opponent: TacticsOpponent) -> bool:
	for pawn: TacticsPawn in opponent.get_children():
		if not pawn.center():
			return false
	return true


## Selects a pawn for the opponent to control
##
## @param opponent: The TacticsOpponent node
func choose_pawn(opponent: TacticsOpponent) -> void:
	arena.reset_all_tile_markers()
	for p: TacticsPawn in opponent.get_children():
		if p.can_act() and p.is_alive():
			res.curr_pawn = p
			res.stage = res.STAGE_SHOW_ACTIONS
			return


## Initiates the opponent's pawn to chase the nearest enemy
##
## @param opponent: The TacticsOpponent node
## @param player_node: The player's node
func chase_nearest_enemy(opponent: TacticsOpponent, player_node: Node) -> void:
	if res.curr_pawn.can_pawn_move():
		arena.reset_all_tile_markers()
		arena.process_surrounding_tiles(res.curr_pawn.get_tile(), res.curr_pawn.res.mp_current, opponent.get_children())
		arena.mark_reachable_tiles(res.curr_pawn.get_tile(), res.curr_pawn.res.mp_current)
		
		var to: TacticsTile = arena.get_nearest_target_adjacent_tile(res.curr_pawn, player_node.get_children())
		res.curr_pawn.res.pathfinding_tilestack = arena.get_pathfinding_tilestack(to)
		camera.target = to
		if DebugLog.debug_enabled:
			print_rich("[color=orange]", res.curr_pawn, " moving to [i]", to, "[/i][/color]")
			print_rich("[color=orange]Through: [i]", res.curr_pawn.res.pathfinding_tilestack, "[/i][/color]")
			print_rich("[color=cyan]Camera target updated to destination tile.[/color]")
		res.stage = res.STAGE_SHOW_MOVEMENTS
	else:
		# No MP left -- skip straight to attacking rather than looping forever
		res.stage = res.STAGE_SELECT_LOCATION


## Checks if the opponent's pawn has finished moving
func is_pawn_done_moving() -> void:
	if res.curr_pawn.res.pathfinding_tilestack.is_empty():
		if DebugLog.debug_enabled:
			print_rich("[color=orange]Pawn is done moving.[/color]")
		res.stage = res.STAGE_SELECT_LOCATION


## Selects the best spell for the opponent to cast, following the
## attack-first priority rule:
## 1. Try the strongest affordable Damage spell with a valid enemy in range.
## 2. If no attack is possible, fall back to a Heal/Shield spell targeting
##    the most-hurt ally in range.
## 3. If nothing is castable, end this pawn's turn.
func choose_pawn_to_attack() -> void:
	var pawn: TacticsPawn = res.curr_pawn
	var allies: Array = pawn.get_parent().get_children()
	var enemies: Array = res.targets.get_children()
	
	# --- Step 1: Find the best damage spell + target ---
	var best_dmg_spell: SpellResource = null
	var best_dmg_target: TacticsPawn = null
	for spell: SpellResource in pawn.stats.spells:
		if spell.effect_type != SpellResource.EffectType.DAMAGE:
			continue
		if not pawn.res.can_cast_spell(spell):
			continue
		arena.reset_all_tile_markers()
		arena.process_surrounding_tiles(pawn.get_tile(), float(spell.max_range))
		arena.mark_spell_targets(pawn.get_tile(), spell, pawn)
		var target: TacticsPawn = arena.get_best_spell_target(spell, pawn, enemies)
		if target:
			# Prefer spell with highest damage
			if not best_dmg_spell or spell.damage > best_dmg_spell.damage:
				best_dmg_spell = spell
				best_dmg_target = target
	
	if best_dmg_spell and best_dmg_target:
		# Re-mark tiles for the chosen spell so STAGE_MOVE_PAWN has a consistent state
		arena.reset_all_tile_markers()
		arena.process_surrounding_tiles(pawn.get_tile(), float(best_dmg_spell.max_range))
		arena.mark_spell_targets(pawn.get_tile(), best_dmg_spell, pawn)
		res.selected_spell = best_dmg_spell
		res.attackable_pawn = best_dmg_target
		camera.target = best_dmg_target
		controls.set_actions_menu_visibility(true, best_dmg_target)
		res.stage = res.STAGE_MOVE_PAWN
		return
	
	# --- Step 2: Fall back to heal/shield if no attack was possible ---
	var best_support_spell: SpellResource = null
	var best_support_target: TacticsPawn = null
	for spell: SpellResource in pawn.stats.spells:
		if spell.effect_type == SpellResource.EffectType.DAMAGE:
			continue
		if not pawn.res.can_cast_spell(spell):
			continue
		var candidates: Array = []
		match spell.target_type:
			SpellResource.TargetType.SELF_ONLY:
				candidates = [pawn]
			SpellResource.TargetType.SELF_AND_TEAM:
				candidates = allies
			SpellResource.TargetType.EVERYONE:
				candidates = allies + enemies
			_:
				candidates = enemies
		arena.reset_all_tile_markers()
		arena.process_surrounding_tiles(pawn.get_tile(), float(spell.max_range))
		arena.mark_spell_targets(pawn.get_tile(), spell, pawn)
		var target: TacticsPawn = arena.get_best_spell_target(spell, pawn, candidates)
		if target:
			best_support_spell = spell
			best_support_target = target
			break  # take the first available support spell
	
	if best_support_spell and best_support_target:
		arena.reset_all_tile_markers()
		arena.process_surrounding_tiles(pawn.get_tile(), float(best_support_spell.max_range))
		arena.mark_spell_targets(pawn.get_tile(), best_support_spell, pawn)
		res.selected_spell = best_support_spell
		res.attackable_pawn = best_support_target
		camera.target = best_support_target
		res.stage = res.STAGE_MOVE_PAWN
		return
	
	# --- Step 3: Nothing castable, end this pawn's turn ---
	pawn.end_pawn_turn()
	res.curr_pawn = null
	res.stage = res.STAGE_SELECT_PAWN
