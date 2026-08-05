class_name CombatSpawnService
extends RefCounted
## Places pawns onto a combat arena's fixed 8-a-side spawn tiles at runtime.
##
## Unlike hand-authored combat levels (e.g. [code]test_level.tscn[/code]), where pawns are
## direct scene children with baked [Transform3D] positions, procedurally-generated combat
## arenas don't know their tile layout until [method ProceduralTacticsArena._generate_tiles]
## runs. This service bridges that gap: it looks up the "spawn_player_N" / "spawn_enemy_N"
## tile groups [ProceduralTacticsArena] tags from a map's [code]combat_spawns[/code] data,
## and instantiates + positions one [TacticsPawn] per unit onto a randomly-assigned,
## unused slot on the given side.
##
## A map is not required to define all 8 slots for a side -- e.g. a small map might only
## have 4 enemy spawn tiles. This service only assigns units to whichever slots actually
## exist on the arena; if a team has fewer units than there are slots (of any kind -- map
## has fewer than 8, or the roster itself is smaller), the remaining slots are simply left
## empty -- no placeholder/dummy units, no error. Units beyond the number of available
## slots are ignored.
##
## Used by: [CombatLevel]

const PAWN_SCENE: PackedScene = preload("res://data/modules/tactics/level/pawn/pawn.tscn")
const EXPERTISE_SCENE: PackedScene = preload("res://data/modules/stats/expertise/expertise.tscn")

## Number of spawn slots per side. Matches the fixed 8-a-side team size everywhere else
## in the project (map editor, combat_spawns JSON schema).
const SLOTS_PER_SIDE: int = 8


## Instantiates and places one pawn per entry in [param units] onto [param arena]'s
## "spawn_{group_prefix}_N" tiles, parented under [param parent_node] (typically a
## [TacticsPlayer] or [TacticsOpponent]).[br]
## Slot assignment is randomized among whichever slots actually exist on the arena for
## this side (a map isn't required to define all 8). Extra units beyond the number of
## available slots are ignored; unused slots are simply left empty.
## [param arena] The [TacticsArena] whose "Tiles" node holds the spawn-tagged tiles
## [param parent_node] The node to parent instantiated pawns under
## [param group_prefix] Either "player" or "enemy" -- selects "spawn_player_N"/"spawn_enemy_N"
## [param units] The [StatsResource] for each unit to spawn
static func spawn_team(arena: TacticsArena, parent_node: Node, group_prefix: String, units: Array[StatsResource]) -> void:
	var slot_tiles: Array[TacticsTile] = _find_existing_slot_tiles(arena, group_prefix)
	slot_tiles.shuffle()
	
	var unit_count: int = mini(units.size(), slot_tiles.size())
	for i: int in range(unit_count):
		_spawn_pawn(parent_node, units[i], slot_tiles[i].global_position)


## Finds every tile actually tagged "spawn_{group_prefix}_N" on [param arena], for N in
## [code]0..SLOTS_PER_SIDE-1[/code].[br]
## A map is not required to define all 8 slots -- slots with no corresponding tile
## (because the map's [code]combat_spawns[/code] data didn't include that index) are
## simply skipped, not treated as an error.
## [param arena] The [TacticsArena] to search
## [param group_prefix] Either "player" or "enemy"
## [returns] Array of the [TacticsTile]s that exist for this side (size 0-8)
static func _find_existing_slot_tiles(arena: TacticsArena, group_prefix: String) -> Array[TacticsTile]:
	var result: Array[TacticsTile] = []
	for i: int in range(SLOTS_PER_SIDE):
		var tile: TacticsTile = _find_tile_in_group(arena, "spawn_%s_%d" % [group_prefix, i])
		if tile:
			result.append(tile)
	return result


## Instantiates a single [TacticsPawn] (with a configured [Expertise] child) and places it
## at the given world position.
## [param parent_node] The node to parent the new pawn under
## [param stats] The [StatsResource] defining this unit
## [param spawn_position] The world position to place the pawn at (a spawn tile's [member Node3D.global_position])
static func _spawn_pawn(parent_node: Node, stats: StatsResource, spawn_position: Vector3) -> void:
	var pawn: TacticsPawn = PAWN_SCENE.instantiate()
	var expertise: Expertise = EXPERTISE_SCENE.instantiate()
	expertise.starting_stats = stats
	pawn.add_child(expertise)
	
	parent_node.add_child(pawn)
	pawn.global_position = spawn_position


## Finds the [TacticsTile] tagged with the given group under [param arena]'s "Tiles" node.
## [param arena] The [TacticsArena] to search
## [param group] The Godot group name to look for (e.g. "spawn_player_0")
## [returns] The matching tile, or null if none found
static func _find_tile_in_group(arena: TacticsArena, group: String) -> TacticsTile:
	for tile: TacticsTile in arena.get_node("Tiles").get_children():
		if tile.is_in_group(group):
			return tile
	return null
