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
signal story_cutscene_requested(beats_path: String)

const PALACE_REVERSI_PATH: String = "res://data/models/world/story/palace_reversi.json"
const REVERSI_ROUND: int = 4

## The player team's units for this fight.[br]
## There is no party/save system yet -- the caller is expected to provide whatever
## roster is appropriate (e.g. a fixed placeholder team for manual testing, or the
## default test roster [code]main.gd[/code] uses for mob encounters). This level does
## not concern itself with where that roster comes from.
@export var player_roster: Array[StatsResource] = []

## The enemy team's units for this fight -- for mob encounters, populated from the
## triggering mob's roster (see docs/features/phase-3-mobs-and-encounters.md).
@export var enemy_roster: Array[StatsResource] = []

var scripted_reversi: bool = false

## True once [signal combat_ended] has fired, to make sure it only fires once even
## though the check keeps running every physics frame right up until the level unloads.
var _combat_has_ended: bool = false
var _round_index: int = 1
var _reversi_done: bool = false
var cutscene_active: bool = false


func _ready() -> void:
	super._ready()
	if participant and participant.res:
		participant.res.reset_combat_state()
		participant.res.block_convert_ai = scripted_reversi
	CombatSpawnService.spawn_team(arena, player, "player", player_roster)
	CombatSpawnService.spawn_team(arena, opponent, "enemy", enemy_roster)
	_spawn_neighbor_previews()
	BattleJournal.clear()


func _physics_process(delta: float) -> void:
	if _combat_has_ended or cutscene_active:
		return

	super._physics_process(delta)

	if not _has_living_pawns(opponent):
		_snap_living_pawns_to_tiles()
		_combat_has_ended = true
		combat_ended.emit(true)
	elif not _has_living_pawns(player):
		_snap_living_pawns_to_tiles()
		_combat_has_ended = true
		combat_ended.emit(false)


func surrender() -> void:
	if _combat_has_ended:
		return
	_snap_living_pawns_to_tiles()
	_combat_has_ended = true
	combat_ended.emit(false)


func _handle_turn(delta: float) -> void:
	if cutscene_active:
		return
	if participant.can_act(player):
		if not participant.is_configured(player):
			participant.configure(camera, ui_control)
		participant.act(delta, true, player)
	elif participant.can_act(opponent):
		if not participant.is_configured(opponent):
			participant.configure(camera, ui_control)
		participant.act(delta, false, opponent)
	else:
		_round_index += 1
		player.reset_turn(player)
		opponent.reset_turn(opponent)
		if scripted_reversi and not _reversi_done and _round_index == REVERSI_ROUND:
			cutscene_active = true
			story_cutscene_requested.emit(PALACE_REVERSI_PATH)


func finish_scripted_reversi() -> void:
	_reversi_done = true
	_mass_convert_except_rhovan()
	cutscene_active = false


func _mass_convert_except_rhovan() -> void:
	var to_flip: Array[TacticsPawn] = []
	for child: Node in player.get_children():
		var pawn: TacticsPawn = child as TacticsPawn
		if pawn == null or not pawn.is_alive():
			continue
		if _is_rhovan(pawn):
			continue
		to_flip.append(pawn)
	for pawn: TacticsPawn in to_flip:
		SpellResolver.convert_to_side(pawn, opponent)


func _is_rhovan(pawn: TacticsPawn) -> bool:
	if pawn.stats.expertise.strip_edges().to_lower() == "knight":
		return true
	return pawn.stats.override_name.strip_edges().to_lower() == "rhovan"


func _spawn_neighbor_previews() -> void:
	if not arena is ProceduralTacticsArena:
		return
	var proc: ProceduralTacticsArena = arena as ProceduralTacticsArena
	var origin_half: Vector2 = ExplorationMapLayouts.get_half_extent(proc.map_coords)
	if origin_half == Vector2.ZERO:
		return
	camera.boundary_radius = maxf(origin_half.x, origin_half.y) + 8.0
	proc.spawn_neighbor_previews(self)


## Checks whether any pawn under the given participant is still alive.
## [param participant_node] A [TacticsPlayer] or [TacticsOpponent] node
## [returns] Whether at least one child [TacticsPawn] has health remaining
func _has_living_pawns(participant_node: Node) -> bool:
	for pawn: TacticsPawn in participant_node.get_children():
		if pawn.is_alive():
			return true
	return false


func _snap_living_pawns_to_tiles() -> void:
	for parent: Node in [player, opponent]:
		if parent == null:
			continue
		for pawn: TacticsPawn in parent.get_children():
			if not pawn.is_alive():
				continue
			pawn.res.pathfinding_tilestack.clear()
			pawn.res.set_moving(false)
			pawn.res.is_jumping = false
			pawn.res.gravity = Vector3.ZERO
			pawn.velocity = Vector3.ZERO
			pawn.center()


func collect_battle_results(player_won: bool, inv: InventoryService, progress: ProgressService = null) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()

	var xp_pool: int = 0
	var wisdom_sum: int = 0
	var wisdom_n: int = 0
	for child: Node in player.get_children():
		var hero: TacticsPawn = child as TacticsPawn
		if hero and hero.is_alive():
			wisdom_sum += hero.stats.wisdom
			wisdom_n += 1
	var drop_mult: float = CombatFormula.drop_multiplier(int(wisdom_sum / wisdom_n) if wisdom_n > 0 else 0)

	var enemies: Array = []
	var fils_gained: int = 0
	var coords: Vector2i = Vector2i.ZERO
	if arena is ProceduralTacticsArena:
		coords = (arena as ProceduralTacticsArena).map_coords
	for child: Node in opponent.get_children():
		var pawn: TacticsPawn = child as TacticsPawn
		if not pawn or pawn.is_alive():
			continue
		var entry: Dictionary = _pawn_summary(pawn)
		var drops: Array = []
		if player_won:
			var stats_res: StatsResource = pawn.expertise_node.starting_stats if pawn.expertise_node else null
			if stats_res:
				xp_pool += maxi(0, stats_res.xp_reward)
				for item: ItemResource in stats_res.roll_loot(rng, drop_mult):
					var added: bool = false
					if inv:
						added = inv.add_item(item, 1)
					drops.append({
						"item_name": item.item_name,
						"icon": item.icon,
						"added": added,
					})
			var kill_fils: int = RegionLoot.fils_for_kill(pawn.stats.level)
			fils_gained += kill_fils
		entry["drops"] = drops
		enemies.append(entry)
	if player_won:
		var region_drops: Array[ItemResource] = RegionLoot.roll_drops(coords, rng, drop_mult)
		if not enemies.is_empty() and region_drops.size() > 0:
			var host: Dictionary = enemies[0]
			var host_drops: Array = host.get("drops", [])
			for item: ItemResource in region_drops:
				var added2: bool = false
				if inv:
					added2 = inv.add_item(item, 1)
				host_drops.append({
					"item_name": item.item_name,
					"icon": item.icon,
					"added": added2,
				})
			host["drops"] = host_drops
		if inv and fils_gained > 0:
			inv.add_fils(fils_gained)

	var heroes: Array = []
	for child: Node in player.get_children():
		var pawn: TacticsPawn = child as TacticsPawn
		if not pawn:
			continue
		if pawn.res.converted:
			continue
		var entry: Dictionary = _pawn_summary(pawn)
		var hero_id: String = pawn.stats.expertise.strip_edges().to_lower()
		if hero_id == "" and pawn.expertise_node and pawn.expertise_node.starting_stats:
			hero_id = pawn.expertise_node.starting_stats.resource_path.get_file().get_basename()
		if player_won and progress:
			var granted_xp: int = roundi(float(xp_pool) * CombatFormula.xp_multiplier(pawn.stats.wisdom))
			var grant: Dictionary = progress.add_xp(hero_id, granted_xp)
			entry["xp_gained"] = int(grant.get("xp_gained", 0))
			entry["level_before"] = int(grant.get("level_before", 0))
			entry["level_after"] = int(grant.get("level_after", 0))
			entry["xp_after"] = int(grant.get("xp_after", 0))
			entry["xp_to_next"] = int(grant.get("xp_to_next", 0))
			pawn.stats.level = int(grant.get("level_after", pawn.stats.level))
		elif progress:
			entry["xp_gained"] = 0
			entry["level_before"] = progress.get_level(hero_id)
			entry["level_after"] = progress.get_level(hero_id)
			entry["xp_after"] = progress.get_xp(hero_id)
			entry["xp_to_next"] = ProgressService.xp_to_next(progress.get_level(hero_id))
		heroes.append(entry)

	return {
		"player_won": player_won,
		"heroes": heroes,
		"enemies": enemies,
		"xp_pool": xp_pool if player_won else 0,
		"fils_gained": fils_gained if player_won else 0,
	}


func _pawn_summary(pawn: TacticsPawn) -> Dictionary:
	var display: String = pawn.stats.override_name.strip_edges() if pawn.stats.override_name != "" else pawn.stats.expertise.strip_edges()
	if display == "":
		display = "Unknown"
	return {
		"name": display,
		"sprite": pawn.stats.sprite,
		"alive": pawn.is_alive(),
	}
