class_name TacticsParticipantCombatService
extends RefCounted
## Service class for handling combat-related actions
## 
## Parent: [TacticsParticipantService]

## Resource containing participant data and configurations
var res: TacticsParticipantResource
## Resource for camera-related data and configurations
var camera: TacticsCameraResource
## Resource for control-related data and configurations
var controls: TacticsControlsResource


## Initializes the TacticsParticipantCombatService
##
## @param _res: The TacticsParticipantResource to use
## @param _camera: The TacticsCameraResource to use
## @param _controls: The TacticsControlsResource to use
func _init(_res: TacticsParticipantResource, _camera: TacticsCameraResource, _controls: TacticsControlsResource) -> void:
	res = _res
	camera = _camera
	controls = _controls


## Handles the spell-cast or item-use action of the current pawn.
## Routes to [TacticsPawnCombatService.cast_spell_on_pawn] for spells, or
## [InventoryService.use_consumable] for consumable items.
##
## @param delta: Time elapsed since the last frame
## @param is_player: Whether the casting pawn belongs to the player
func attack_pawn(delta: float, is_player: bool) -> void:
	# ── Consumable item path ────────────────────────────────────────────────
	if res.selected_item:
		var item: ItemResource = res.selected_item
		var inv_service: InventoryService = _get_inventory_service()
		if not res.attackable_pawn or not inv_service:
			# Nothing to do — clear and move on
			res.attackable_pawn = null
			res.selected_item = null
			_finish_cast(is_player)
			return
		# Drive the same animation gate used for spells
		if not res.curr_pawn.res.has_applied_spell_effect \
				and res.curr_pawn.res.ap_current >= item.ap_cost \
				and res.curr_pawn.res.wait_delay > TacticsPawnResource.attack_duration(res.curr_pawn) / 4.0:
			inv_service.use_consumable(res.curr_pawn, res.attackable_pawn, item)
		if res.curr_pawn.res.wait_delay < TacticsPawnResource.attack_duration(res.curr_pawn):
			res.curr_pawn.res.wait_delay += delta
			return
		res.curr_pawn.res.wait_delay = 0.0
		res.curr_pawn.res.has_applied_spell_effect = false
		controls.set_actions_menu_visibility(false, res.attackable_pawn)
		camera.target = res.curr_pawn
		res.attackable_pawn = null
		res.selected_item = null
		_finish_cast(is_player)
		return

	# ── Spell path ──────────────────────────────────────────────────────────
	var spell: SpellResource = res.selected_spell

	if not spell or (not res.attackable_pawn and not res.selected_tile):
		if spell:
			res.curr_pawn.res.spend_spell(spell)
		res.attackable_pawn = null
		res.selected_spell = null
		res.selected_tile = null
		_finish_cast(is_player)
		return

	res.curr_pawn.res.spell_origin_tile = res.selected_tile
	if not res.curr_pawn.cast_spell_on_pawn(res.attackable_pawn, spell, delta):
		return

	controls.set_actions_menu_visibility(false, res.attackable_pawn)
	camera.target = res.curr_pawn
	res.attackable_pawn = null
	res.selected_spell = null
	res.selected_tile = null

	_finish_cast(is_player)


## Routes stage after a cast/use resolves.
func _finish_cast(is_player: bool) -> void:
	TacticsCamera.serv.zoom.restore_baseline_zoom()
	if not is_player:
		res.curr_pawn.end_pawn_turn()
		res.stage = res.STAGE_SELECT_PAWN
	else:
		res.stage = res.STAGE_SHOW_ACTIONS


## Walks up from the current pawn to find the session-wide [InventoryService]
## (held on Main). Returns null if none is found (e.g. in headless tests).
func _get_inventory_service() -> InventoryService:
	var node: Node = res.curr_pawn
	while node:
		if node.get("inventory_service") is InventoryService:
			return node.inventory_service
		node = node.get_parent()
	return null
