class_name TacticsPawnResource
extends Resource
## Resource class for managing pawn data and state in the tactics game

## Signal emitted when the pawn moves
signal pawn_moved
## Signal emitted when the pawn attacks
signal pawn_attacked
## Signal emitted when the player explicitly ends this pawn's turn
signal pawn_turn_ended

## Minimum height difference required for the pawn to jump
const MIN_HEIGHT_TO_JUMP: int = 1
## Strength of gravity applied to the pawn
const GRAVITY_STRENGTH: int = 6
## Minimum time required for an attack animation
const MIN_TIME_FOR_ATTACK: float = 1.0
## Number of frames in the pawn's animation
const ANIMATION_FRAMES: int = 1
## AP cost of a single attack action
const ATTACK_AP_COST: int = 7

## Whether the pawn's HUD is currently enabled
var pawn_hud_enabled: bool = false

## Remaining Movement Points this turn (1 MP = 1 tile stepped)
var mp_current: int = 0
## Remaining Action Points this turn (attack costs ATTACK_AP_COST AP)
var ap_current: int = 0
## True once the player has explicitly clicked "End Turn" for this pawn.[br]
## A pawn stays selectable (and shows its action menu) until this is set,
## even if mp_current == 0 and ap_current < ATTACK_AP_COST.
var turn_ended: bool = false

## Whether the pawn is currently jumping
var is_jumping: bool = false
## Whether the pawn is currently moving
var is_moving: bool = false

## The direction the pawn is moving in
var move_direction: Vector3 = Vector3.ZERO
## Stack of tiles representing the pawn's pathfinding route
var pathfinding_tilestack: Array[Variant] = []
## Current gravity vector applied to the pawn
var gravity: Vector3 = Vector3.ZERO
## Delay before the pawn can perform its next action
var wait_delay: float = 0.0
## Speed at which the pawn walks
var walk_speed: int = TacticsConfig.pawn.base_walk_speed


## Resets the pawn's turn, restoring full MP and AP pools.
## Called at the start of each new round (by TacticsParticipantTurnService.reset_turn).
## [param stats] The pawn's Stats node, used to read mp_max and ap_max.
func reset_turn(stats: Stats) -> void:
	mp_current = stats.mp_max
	ap_current = stats.ap_max
	turn_ended = false


## Explicitly ends the pawn's turn (triggered by the "End Turn" button).[br]
## Sets [member turn_ended] to true so the pawn is excluded from the
## team's active pool.  MP and AP pools are left intact (displayed on HUD)
## so the player can see how many resources went unused.
func end_pawn_turn() -> void:
	turn_ended = true
	pawn_turn_ended.emit()


## Spends [constant ATTACK_AP_COST] AP and emits [signal pawn_attacked].[br]
## Called once an attack animation has resolved.
func spend_attack_ap() -> void:
	ap_current = max(0, ap_current - ATTACK_AP_COST)
	pawn_attacked.emit()


## Sets the pawn's moving state and emits the pawn_moved signal if true
##
## @param value: Whether the pawn is moving or not
func set_moving(value: bool) -> void:
	is_moving = value
	if value:
		pawn_moved.emit()
