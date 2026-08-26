class_name TacticsPawnService
extends RefCounted
## Service class for managing pawn operations in the tactics game

## Service for handling pawn movement
var movement: TacticsPawnMovementService
## Service for handling pawn combat
var combat: TacticsPawnCombatService
## Service for handling pawn animations
var animation: TacticsPawnAnimationService
## Service for handling pawn HUD operations
var ui: TacticsPawnHudService
## Reference to the pawn's sprite
var character: TacticsPawnSprite


## Initializes the TacticsPawnService and its sub-services
func _init() -> void:
	movement = TacticsPawnMovementService.new()
	combat = TacticsPawnCombatService.new()
	animation = TacticsPawnAnimationService.new()
	ui = TacticsPawnHudService.new()


## Sets up the pawn service, particularly the animation service
##
## @param pawn: The TacticsPawn to set up
func setup(pawn: TacticsPawn) -> void:
	animation.setup(pawn)


## Processes pawn-related operations every frame
##
## @param pawn: The TacticsPawn to process
## @param delta: Time elapsed since the last frame
func process(pawn: TacticsPawn, delta: float) -> void:
	if _handle_death(pawn):
		return
	movement.move_along_path(pawn, delta)
	animation.start_animator(pawn)
	var body: TacticsPawnSprite = pawn.get_node("Character") as TacticsPawnSprite
	body.rotate_sprite(pawn.global_basis)
	body.advance_frames(delta, pawn.res.is_moving)
	ui.tint_when_unable_to_act(pawn)
	body.tick_hit_react(delta)


## Hides a pawn and disables its collision once its health reaches 0, so it disappears
## from the map (rather than staying visible, permanently tinted grey from
## [method TacticsPawnHudService.tint_when_unable_to_act]) and stops blocking other
## pawns' pathfinding/tile-occupancy checks -- [TacticsTile] has no health awareness, so
## a dead pawn's intact collision would otherwise still register as "occupying" its tile
## forever. There is no death/removal animation (none exists in [code]pawn.tscn[/code]
## yet) -- this hides it immediately.
## [param pawn] The TacticsPawn to check
## [returns] Whether the pawn is dead (in which case the rest of [method process] this frame is skipped)
func _handle_death(pawn: TacticsPawn) -> bool:
	if pawn.is_alive():
		return false
	if pawn.visible:
		pawn.visible = false
		pawn.get_node("CollisionShape3D").disabled = true
		pawn.set_physics_process(false) # Nothing left to do -- stop calling process() on it entirely
	return true


## Initiates an attack on a target pawn
##
## @param pawn: The attacking TacticsPawn
## @param target_pawn: The TacticsPawn being attacked
## @param delta: Time elapsed since the last frame
## @return: Whether the attack was successful
func attack_target_pawn(pawn: TacticsPawn, target_pawn: TacticsPawn, delta: float) -> bool:
	return combat.attack_target_pawn(pawn, target_pawn, delta)

func cast_spell_on_pawn(pawn: TacticsPawn, target_pawn: TacticsPawn, spell: SpellResource, delta: float) -> bool:
	return combat.cast_spell_on_pawn(pawn, target_pawn, spell, delta)
