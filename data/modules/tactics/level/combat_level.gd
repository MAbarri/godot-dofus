class_name CombatLevel
extends TacticsLevel
## Generic, reusable combat level -- the combat counterpart to [ExplorationLevel]/
## [ProceduralTacticsArena].
##
## Unlike [code]test_level.tscn[/code] (which hand-places pawns as scene children with
## baked transforms), this template has empty [TacticsPlayer]/[TacticsOpponent] nodes and
## spawns pawns at runtime via [CombatSpawnService], positioning them onto the arena's
## "spawn_player_N"/"spawn_enemy_N" tiles (tagged by [ProceduralTacticsArena] from the
## map's [code]combat_spawns[/code] data). This means the same template scene works for
## any map coordinates -- the caller only needs to set the [TacticsArena] child's
## [member ProceduralTacticsArena.map_coords] and this level's [member player_roster] /
## [member enemy_roster] before adding it to the tree.
##
## Also detects when combat is over (one side has no living pawns left) and emits
## [signal combat_ended] -- there is no other win/lose detection anywhere else in the
## project, so this is the single source of truth for "is this fight over".
##
## Used by: [code]data/main.gd[/code] (see [code]load_combat_map[/code])

## Emitted once, the first physics frame either side has no living pawns left.
## [param player_won] True if the enemy team was wiped out first, false if the player's was.
signal combat_ended(player_won: bool)

## The player team's units for this fight.[br]
## There is no party/save system yet -- the caller is expected to provide whatever
## roster is appropriate (e.g. a fixed placeholder team for manual testing, or the
## default test roster [code]main.gd[/code] uses for mob encounters). This level does
## not concern itself with where that roster comes from.
@export var player_roster: Array[StatsResource] = []

## The enemy team's units for this fight -- for mob encounters, populated from the
## triggering mob's roster (see docs/features/phase-3-mobs-and-encounters.md).
@export var enemy_roster: Array[StatsResource] = []

## True once [signal combat_ended] has fired, to make sure it only fires once even
## though the check keeps running every physics frame right up until the level unloads.
var _combat_has_ended: bool = false


func _ready() -> void:
	super._ready() # Sets up arena/participant/player/opponent refs, configures tiles
	CombatSpawnService.spawn_team(arena, player, "player", player_roster)
	CombatSpawnService.spawn_team(arena, opponent, "enemy", enemy_roster)


func _physics_process(delta: float) -> void:
	super._physics_process(delta) # Runs the normal turn-stage state machine unchanged
	
	if _combat_has_ended:
		return
	
	# Both spawn_team() calls above already completed (synchronously, in _ready())
	# before this can ever run, so it's safe to check pawn counts from frame 1.
	if not _has_living_pawns(opponent):
		_combat_has_ended = true
		combat_ended.emit(true)
	elif not _has_living_pawns(player):
		_combat_has_ended = true
		combat_ended.emit(false)


## Checks whether any pawn under the given participant is still alive.
## [param participant_node] A [TacticsPlayer] or [TacticsOpponent] node
## [returns] Whether at least one child [TacticsPawn] has health remaining
func _has_living_pawns(participant_node: Node) -> bool:
	for pawn: TacticsPawn in participant_node.get_children():
		if pawn.is_alive():
			return true
	return false
