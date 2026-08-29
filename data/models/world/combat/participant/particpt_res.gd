class_name TacticsParticipantResource
extends Resource
## Attributes & signals of the tactics participant.
## 
## Dependency of: [TacticsParticipant]

## Signal emitted when a turn is skipped
signal called_skip_turn

#region Stage Selection
## Constant for the pawn selection stage
const STAGE_SELECT_PAWN: int = 0
## Constant for the action display stage (hotbar shown, movement tiles highlighted)
const STAGE_SHOW_ACTIONS: int = 1
## Constant for the movement display stage (legacy, now merged into STAGE_SHOW_ACTIONS)
const STAGE_SHOW_MOVEMENTS: int = 2
## Constant for the location selection stage
const STAGE_SELECT_LOCATION: int = 3
## Constant for the pawn movement stage
const STAGE_MOVE_PAWN: int = 4
## Constant for the spell-target display stage
const STAGE_DISPLAY_TARGETS: int = 5
## Constant for the spell-target selection stage
const STAGE_SELECT_ATTACK_TARGET: int = 6
## Constant for the spell execution stage
const STAGE_ATTACK: int = 7
## The current stage of the participant's turn
var stage: int = 0
#endregion

## The currently active pawn
var curr_pawn: TacticsPawn = null:
	set(val):
		curr_pawn = val
		DebugLog.debug_nospam("pawn", val)
## The pawn chosen as the spell target
var attackable_pawn: TacticsPawn = null
## The spell the player (or AI) has selected to cast this action
var selected_spell: SpellResource = null
## The consumable item the player has selected to use this action.
## Mutually exclusive with [member selected_spell]: only one is set at a time.
## Uses the same targeting stages (DISPLAY_TARGETS → SELECT_ATTACK_TARGET → ATTACK)
## as spells; the stage-machine reads [member selected_item] when [member selected_spell] is null.
var selected_item: ItemResource = null
var selected_tile: TacticsTile = null
## The node containing the target pawns
var targets: Node = null

## Flag to control the display of opponent stats
var display_opponent_stats: bool = false
## Flag indicating if the turn has just started
var turn_just_started: bool = true
var block_convert_ai: bool = false
var ai_pause: float = 0.0
const AI_STAGE_PAUSE: float = 0.7
const AI_ATTACK_PAUSE: float = 0.55


func reset_combat_state() -> void:
	stage = STAGE_SELECT_PAWN
	curr_pawn = null
	attackable_pawn = null
	selected_spell = null
	selected_item = null
	selected_tile = null
	targets = null
	turn_just_started = true
	block_convert_ai = false
	ai_pause = 0.0


## Emits the skip_turn signal
func skip_turn() -> void:
	called_skip_turn.emit()
