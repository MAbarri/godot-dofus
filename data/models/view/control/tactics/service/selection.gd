class_name TacticsControlsSelectionService
extends RefCounted
## Service class for managing pawn and tile selection in the Tactics game.

## Reference to the TacticsParticipantResource.
var participant: TacticsParticipantResource
## Reference to the TacticsArenaResource.
var arena: TacticsArenaResource
## Reference to the TacticsControlsResource.
var controls: TacticsControlsResource
## Reference to the TacticsCameraResource.
var t_cam: TacticsCameraResource
## Reference to the TacticsControlsInputService.
var input_service: TacticsControlsInputService


## Initializes the TacticsControlsSelectionService with necessary resources and services.
func _init(_participant: TacticsParticipantResource, _arena: TacticsArenaResource, _controls: TacticsControlsResource, _t_cam: TacticsCameraResource, _input_service: TacticsControlsInputService) -> void:
	participant = _participant
	arena = _arena
	controls = _controls
	t_cam = _t_cam
	input_service = _input_service


## Handles the selection of a pawn.
func select_pawn(player: TacticsPlayer, ctrl: TacticsControls) -> void:
	arena.reset_all_tile_markers()
	if ctrl.curr_pawn:
		controls.set_actions_menu_visibility(false, participant.curr_pawn)
	
	ctrl.curr_pawn = _select_hovered_pawn(ctrl)
	if not ctrl.curr_pawn:
		return
	else:
		# Hover override: show hovered pawn's stats even before they're selected
		controls.update_stats_preview(ctrl.curr_pawn)
	
	if TacticsCameraResource.accept_pressed() and ctrl.curr_pawn.can_act():
		if ctrl.curr_pawn in player.get_children():
			t_cam.target = ctrl.curr_pawn
			participant.curr_pawn = ctrl.curr_pawn
			controls.set_actions_menu_visibility(true, participant.curr_pawn)
			participant.stage = 1


## Selects the pawn currently hovered by the mouse.
func _select_hovered_pawn(ctrl: TacticsControls) -> PhysicsBody3D:
	var pawn: TacticsPawn = input_service.get_3d_canvas_mouse_position(2, ctrl)
	var tile: TacticsTile = input_service.get_3d_canvas_mouse_position(1, ctrl) if not pawn else pawn.get_tile()
	arena.mark_hover_tile(tile)
	return pawn if pawn else tile.get_tile_occupier() if tile else null


## Selects the tile currently hovered by the mouse.
func _select_hovered_tile(ctrl: TacticsControls) -> TacticsTile:
	var pawn: TacticsPawn = input_service.get_3d_canvas_mouse_position(2, ctrl)
	var tile: TacticsTile = input_service.get_3d_canvas_mouse_position(1, ctrl) if not pawn else pawn.get_tile()
	arena.mark_hover_tile(tile)
	return tile


## Handles the selection of a new location for the current pawn.
func select_new_location(ctrl: TacticsControls) -> void:
	var tile: TacticsTile = input_service.get_3d_canvas_mouse_position(1, ctrl)
	arena.mark_hover_tile(tile)
	if not TacticsCameraResource.accept_pressed():
		return
	if input_service.is_mouse_hovering_ui_elem(ctrl):
		return
	if tile and tile.reachable:
		ctrl.show_action_confirm(ActionConfirmPanel.KIND_MOVE, tile)
		return
	if ctrl.is_action_confirm_open():
		ctrl.hide_action_confirm()
		return
	if tile and ctrl.curr_pawn and tile == ctrl.curr_pawn.get_tile():
		return
	ctrl.hide_action_confirm()
	player_wants_to_cancel()


## Handles the selection of a spell/item target pawn.[br]
## The range is displayed on ALL tiles in range (empty or occupied) -- faction
## validation only happens here at click-confirmation time.
func select_pawn_to_attack(ctrl: TacticsControls) -> void:
	controls.set_actions_menu_visibility(true, participant.curr_pawn)
	var tile: TacticsTile = _select_hovered_tile(ctrl)
	
	# Resolve target from the hovered tile
	var occupier: TacticsPawn = tile.get_tile_occupier() if tile else null
	
	# Resolve active action (spell takes priority, then item)
	var action: Resource = participant.selected_spell if participant.selected_spell else participant.selected_item
	if action and action.target_type == SpellResource.TargetType.SELF_ONLY:
		participant.attackable_pawn = participant.curr_pawn
	else:
		participant.attackable_pawn = occupier
	
	if participant.attackable_pawn:
		# Hover override: show hovered target's stats while aiming
		controls.update_stats_preview(participant.attackable_pawn)
	if action is SpellResource:
		var origin: TacticsTile = tile if tile and tile.attackable else null
		arena.mark_aoe_preview(origin, participant.curr_pawn, action as SpellResource)
	else:
		arena.mark_aoe_preview(null, null, null)
	
	if not TacticsCameraResource.accept_pressed():
		return
	if input_service.is_mouse_hovering_ui_elem(ctrl):
		return
	if tile and tile.attackable:
		if _is_valid_spell_target(action, participant.curr_pawn, participant.attackable_pawn, tile):
			ctrl.show_action_confirm(ActionConfirmPanel.KIND_CAST, tile)
		return
	if ctrl.is_action_confirm_open():
		ctrl.hide_action_confirm()
		return
	ctrl.hide_action_confirm()
	player_wants_to_cancel()


## Returns true if [param target_pawn] (or the tile itself for area spells) is
## a valid target for [param action] (a [SpellResource] or [ItemResource]) cast by [param caster].
func _is_valid_spell_target(action: Resource, caster: TacticsPawn, target: TacticsPawn, _tile: TacticsTile) -> bool:
	if not action:
		return false
	if action is SpellResource and (action as SpellResource).allows_empty_origin() and target == null:
		return true
	match action.target_type:
		SpellResource.TargetType.SELF_ONLY:
			return target == caster
		SpellResource.TargetType.ENEMIES_ONLY:
			return target != null and target.get_parent() != caster.get_parent() and target.is_alive()
		SpellResource.TargetType.SELF_AND_TEAM:
			return target != null and (target == caster or target.get_parent() == caster.get_parent()) and target.is_alive()
		SpellResource.TargetType.EVERYONE:
			return target != null and target.is_alive()
	return false


## Handles the player's intention to cancel.[br]
## Backs out one level:[br]
## - From attack-related stages (5+) → returns to stage 1 (SHOW_ACTIONS),
##   which immediately re-highlights movement tiles if the pawn can still move.[br]
## - From move-related stages (1–4) → fully deselects (stage 0), since there is
##   no longer a separate "action menu without tiles" intermediate state.
func player_wants_to_cancel() -> void:
	var was_targeting: bool = participant.stage > 4
	participant.selected_spell = null
	participant.selected_item = null
	participant.stage = 1 if participant.stage > 4 else 0
	if was_targeting:
		TacticsCamera.serv.zoom.restore_baseline_zoom()


func confirm_pending_action(ctrl: TacticsControls, kind: int, tile: TacticsTile) -> void:
	if kind == ActionConfirmPanel.KIND_MOVE:
		if tile == null or not tile.reachable or ctrl.curr_pawn == null:
			return
		ctrl.curr_pawn.res.pathfinding_tilestack = arena.get_pathfinding_tilestack(tile)
		t_cam.target = tile
		participant.stage = 4
		return
	var action: Resource = participant.selected_spell if participant.selected_spell else participant.selected_item
	var occupier: TacticsPawn = tile.get_tile_occupier() if tile else null
	if action and action.target_type == SpellResource.TargetType.SELF_ONLY:
		occupier = participant.curr_pawn
	if tile == null or not tile.attackable:
		return
	if not _is_valid_spell_target(action, participant.curr_pawn, occupier, tile):
		return
	participant.attackable_pawn = occupier
	participant.selected_tile = tile
	t_cam.target = occupier if occupier else participant.curr_pawn
	participant.stage = 7


## Handles the player's intention to wait.
func player_wants_to_end_turn() -> void:
	participant.curr_pawn.end_pawn_turn()
	participant.stage = 0


## Handles the player's intention to skip turn.
func player_wants_to_skip_turn() -> void:
	participant.skip_turn()


## Handles the player selecting a spell from the hotbar.[br]
## Sets [member TacticsParticipantResource.selected_spell] and enters
## STAGE_DISPLAY_TARGETS (5) so targeting can begin.
func player_wants_to_cast(spell: SpellResource) -> void:
	if not participant.curr_pawn or not participant.curr_pawn.can_cast_spell(spell):
		return
	participant.selected_spell = spell
	participant.selected_item = null
	participant.stage = 5
	TacticsCamera.serv.zoom.zoom_out_for_targeting(20.0)


## Handles the player selecting a consumable item from the hotbar.[br]
## Sets [member TacticsParticipantResource.selected_item] and enters
## STAGE_DISPLAY_TARGETS (5) so targeting can begin.
## Requires an [InventoryService] to check quantity and AP affordability.
func player_wants_to_use_item(item: ItemResource, inv_service: InventoryService) -> void:
	if not participant.curr_pawn:
		return
	if not participant.curr_pawn.can_act():
		return
	if participant.curr_pawn.res.ap_current < item.ap_cost:
		return
	if inv_service.get_quantity(item) <= 0:
		return
	participant.selected_item = item
	participant.selected_spell = null
	participant.stage = 5
	TacticsCamera.serv.zoom.zoom_out_for_targeting(20.0)


## Legacy single-attack shortcut -- selects the first castable damage spell.
## Kept so any legacy call sites don't break immediately.
func player_wants_to_attack() -> void:
	for spell: SpellResource in participant.curr_pawn.stats.spells:
		if spell.effect_type == SpellResource.EffectType.DAMAGE and participant.curr_pawn.can_cast_spell(spell):
			player_wants_to_cast(spell)
			return
