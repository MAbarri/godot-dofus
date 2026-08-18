class_name TacticsExplorer
extends Node3D
## Manages the single leader pawn used in exploration mode.
##
## Unlike [TacticsParticipant], there is no turn system here -- the explorer
## simply owns one [TacticsPawn] (the "leader") that the player moves freely
## around the map.[br]
## Used by: [ExplorationLevel]


## Returns the leader pawn (first [TacticsPawn] child of this node)
func get_leader() -> TacticsPawn:
	for child: Node in get_children():
		if child is TacticsPawn:
			return child
	return null


## Teleports the leader pawn to the given world position.[br]
## Used when entering a map through a transition, or on the initial spawn.
## [param spawn_position] The world position to teleport the leader to
func place_leader_at(spawn_position: Vector3) -> void:
	var leader: TacticsPawn = get_leader()
	if not leader:
		return
	leader.res.pathfinding_tilestack.clear()
	leader.res.set_moving(false)
	leader.res.is_jumping = false
	leader.res.gravity = Vector3.ZERO
	leader.velocity = Vector3.ZERO
	leader.global_position = spawn_position
	var tile_cast: RayCast3D = leader.get_node_or_null("Tile") as RayCast3D
	if tile_cast:
		tile_cast.force_raycast_update()


## Checks whether the leader pawn has settled onto its tile
## [returns] Whether the leader is configured and ready to be controlled
func is_configured() -> bool:
	var leader: TacticsPawn = get_leader()
	if not leader:
		return false
	return leader.center()
