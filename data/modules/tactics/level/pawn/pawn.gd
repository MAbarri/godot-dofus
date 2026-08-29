class_name TacticsPawn
extends CharacterBody3D
## Represents a pawn in the tactics game, handling movement, combat, and state management

## Resource containing control-related data and configurations
@export var controls: TacticsControlsResource = load("res://data/models/view/control/tactics/control.tres")

## Resource containing pawn-specific data and configurations
var res: TacticsPawnResource
## Service handling pawn-related logic and operations
var serv: TacticsPawnService

## Reference to the Stats node, handling pawn statistics
@onready var stats: Stats = $Expertise/Stats
## Reference to the Expertise node (holds the base [StatsResource] this pawn was spawned from)
@onready var expertise_node: Expertise = $Expertise
## The expertise (class or type) of the pawn
@onready var expertise: String = $Expertise/Stats.expertise
## Reference to the TacticsPawnSprite node, handling visual representation
@onready var character: TacticsPawnSprite = $Character


## Initializes the TacticsPawn node
func _ready() -> void:
	res = TacticsPawnResource.new()
	serv = TacticsPawnService.new()
	serv.setup(self)
	controls.set_actions_menu_visibility(false, self)
	# Pools are initialised to 0 at construction; reset_turn() fills them once
	# the pawn is added to an arena and stats have been imported.
	res.reset_turn(stats)


## Processes pawn logic every physics frame
##
## @param delta: Time elapsed since the last frame
func _physics_process(delta: float) -> void:
	serv.process(self, delta)


## Centers the pawn on its current tile
##
## @return: Whether the centering operation was successful
func center() -> bool:
	return character.adjust_to_center(self)


## Gets the tile the pawn is currently on
##
## @return: The TacticsTile the pawn is on
func get_tile() -> TacticsTile:
	var hit: Node = $Tile.get_collider() as Node
	while hit:
		if hit is TacticsTile:
			return hit as TacticsTile
		hit = hit.get_parent()
	return null


## Checks if the pawn is alive
##
## @return: Whether the pawn's current health is above 0
func is_alive() -> bool:
	return stats.curr_health > 0


## Checks if the pawn can move this turn.[br]
## True when MP > 0, turn not yet ended, and pawn is alive.
func can_pawn_move() -> bool:
	return res.mp_current > 0 and not res.turn_ended and is_alive()


## Checks if the pawn can cast a specific spell this turn.
## True when the spell is affordable (AP), within cast-count limit, turn not ended, and pawn is alive.
func can_cast_spell(spell: SpellResource) -> bool:
	return res.can_cast_spell(spell) and not res.turn_ended and is_alive()


## Returns true if the pawn has any spell it can still cast (used by UI/AI).
func can_pawn_attack() -> bool:
	for spell: SpellResource in stats.spells:
		if can_cast_spell(spell):
			return true
	return false


## Checks if the pawn can perform any action this turn.[br]
## True as long as the turn has not been explicitly ended and the pawn is alive.
func can_act() -> bool:
	return not res.turn_ended and is_alive()


## Resets the pawn's turn, restoring full MP and AP pools.
func reset_turn() -> void:
	res.reset_turn(stats)
	var tick: Dictionary = SpellResolver.tick_statuses(stats, res)
	var dot: int = int(tick.get("dot", 0))
	if dot > 0:
		CombatFloatText.show_damage(self, dot, false, SpellResource.DamageType.PHYSICAL)
	if bool(tick.get("skipped", false)):
		res.turn_ended = true


## Re-derives this pawn's stats from its base [StatsResource] + current equipment.
## Call this after an equip/unequip change made mid-session (e.g. from the
## inventory panel) so a live, already-spawned pawn reflects the change immediately.
func recompute_stats(inv_service: InventoryService) -> void:
	if not expertise_node or not expertise_node.starting_stats:
		return
	var old_ap: int = stats.ap_max
	var old_mp: int = stats.mp_max
	var ap_over: int = maxi(0, res.ap_current - old_ap)
	var mp_over: int = maxi(0, res.mp_current - old_mp)
	stats.recompute(expertise_node.starting_stats, inv_service)
	if ap_over > 0:
		res.ap_current = stats.ap_max + ap_over
	else:
		var ap_gain: int = stats.ap_max - old_ap
		if ap_gain > 0:
			res.ap_current += ap_gain
		res.ap_current = clampi(res.ap_current, 0, stats.ap_max)
	if mp_over > 0:
		res.mp_current = stats.mp_max + mp_over
	else:
		var mp_gain: int = stats.mp_max - old_mp
		if mp_gain > 0:
			res.mp_current += mp_gain
		res.mp_current = clampi(res.mp_current, 0, stats.mp_max)


## Ends the pawn's turn
func end_pawn_turn() -> void:
	res.end_pawn_turn()


## Executes a spell cast on a target pawn (called every frame during STAGE_ATTACK
## until the animation resolves and the method returns true).
## [param spell] The SpellResource being cast
func cast_spell_on_pawn(target_pawn: TacticsPawn, spell: SpellResource, delta: float) -> bool:
	return serv.cast_spell_on_pawn(self, target_pawn, spell, delta)


## Legacy wrapper kept for any lingering call sites -- delegates to cast_spell_on_pawn
## using the first damage spell in the pawn's list (or a no-op if none found).
func attack_target_pawn(target_pawn: TacticsPawn, delta: float) -> bool:
	for spell: SpellResource in stats.spells:
		if spell.effect_type == SpellResource.EffectType.DAMAGE and res.can_cast_spell(spell):
			return cast_spell_on_pawn(target_pawn, spell, delta)
	return true  # no spell available, skip cleanly


## Moves the pawn along its designated path
func move_along_path(delta: float) -> void:
	serv.movement.move_along_path(self, delta)
