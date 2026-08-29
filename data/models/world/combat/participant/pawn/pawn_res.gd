class_name TacticsPawnResource
extends Resource
## Resource class for managing pawn data and state in the tactics game

## Signal emitted when the pawn moves
signal pawn_moved
## Signal emitted when the pawn casts a spell (formerly "attacked")
signal pawn_attacked
## Signal emitted when the player explicitly ends this pawn's turn
signal pawn_turn_ended

## Minimum height difference required for the pawn to jump
const MIN_HEIGHT_TO_JUMP: int = 1
## Strength of gravity applied to the pawn
const GRAVITY_STRENGTH: int = 6
## Minimum time required for a spell animation wind-up
const MIN_TIME_FOR_ATTACK: float = 1.0
const MIN_TIME_FOR_ATTACK_AI: float = 2.0
const AI_WALK_SPEED: int = 4
## Number of frames in the pawn's animation
const ANIMATION_FRAMES: int = 1
## Legacy AP cost constant -- kept for compatibility; spells define their own ap_cost
const ATTACK_AP_COST: int = 7

## Whether the pawn's HUD is currently enabled
var pawn_hud_enabled: bool = false

## Remaining Movement Points this turn (1 MP = 1 tile stepped)
var mp_current: int = 0
## Remaining Action Points this turn
var ap_current: int = 0
## True once the player has explicitly clicked "End Turn" for this pawn.[br]
## A pawn stays selectable (and shows its hotbar) until this is set,
## even if resources are fully depleted.
var turn_ended: bool = false

## Current shield points.  Absorbs incoming damage before health is reduced.
## Stacks additively; persists across turns until spent by damage.
var shield_current: int = 0

## Per-spell cast counter for the current turn.[br]
## Keys are [SpellResource] instances; values are the number of times cast so far.
## Reset to an empty dict at turn start alongside AP/MP.
var spell_casts: Dictionary = {}
var spell_cooldowns: Dictionary = {}

## Guards the per-frame animation gate in TacticsPawnCombatService so the spell
## effect and AP spend fire exactly once per cast, not once per frame.
var has_applied_spell_effect: bool = false
var statuses: Array[Dictionary] = []
var is_reflecting: bool = false
var spell_origin_tile: TacticsTile = null
var converted: bool = false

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


static func attack_duration(pawn: TacticsPawn) -> float:
	if pawn != null and is_instance_valid(pawn) and pawn.get_parent() is TacticsOpponent:
		return MIN_TIME_FOR_ATTACK_AI
	return MIN_TIME_FOR_ATTACK


## Resets the pawn's turn, restoring full MP and AP pools and clearing spell cast counts.
## [param stats] The pawn's Stats node, used to read mp_max and ap_max.
func reset_turn(stats: Stats) -> void:
	mp_current = stats.mp_max
	ap_current = stats.ap_max
	turn_ended = false
	spell_casts.clear()
	_tick_spell_cooldowns()
	is_reflecting = false
	spell_origin_tile = null


## Explicitly ends the pawn's turn (triggered by the "End Turn" button).
func end_pawn_turn() -> void:
	turn_ended = true
	pawn_turn_ended.emit()
	BattleJournal.add_turn_finished()


## Returns how many times [param spell] has been cast this turn.
func get_spell_cast_count(spell: SpellResource) -> int:
	return spell_casts.get(spell, 0)


## Records one cast of [param spell] and spends its AP cost.
## Emits [signal pawn_attacked].
func spend_spell(spell: SpellResource) -> void:
	spell_casts[spell] = get_spell_cast_count(spell) + 1
	ap_current = max(0, ap_current - spell.ap_cost)
	if spell.cooldown_turns > 0:
		spell_cooldowns[spell] = spell.cooldown_turns
	pawn_attacked.emit()


func get_spell_cooldown(spell: SpellResource) -> int:
	return int(spell_cooldowns.get(spell, 0))


func can_cast_spell(spell: SpellResource) -> bool:
	return ap_current >= spell.ap_cost \
		and get_spell_cast_count(spell) < spell.max_casts_per_turn \
		and get_spell_cooldown(spell) <= 0


func _tick_spell_cooldowns() -> void:
	var kept: Dictionary = {}
	for spell: Variant in spell_cooldowns.keys():
		var left: int = int(spell_cooldowns[spell]) - 1
		if left > 0:
			kept[spell] = left
	spell_cooldowns = kept


## Legacy helper kept so pawn/service/combat.gd can still call this during
## the animation gate phase.  Delegates to [method spend_spell].
func spend_attack_ap() -> void:
	ap_current = max(0, ap_current - ATTACK_AP_COST)
	pawn_attacked.emit()


## Sets the pawn's moving state and emits the pawn_moved signal if true
func set_moving(value: bool) -> void:
	is_moving = value
	if value:
		pawn_moved.emit()
