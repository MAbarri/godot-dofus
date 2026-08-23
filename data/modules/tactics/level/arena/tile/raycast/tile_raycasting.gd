class_name TacticsTileRaycast
extends Node3D
## Handles raycasting operations for TacticsTile.
##
## This class is responsible for detecting neighboring tiles and objects above the tile.
## It is typically instantiated as a child of TacticsTile.

## Maps a compass direction to its RayCast3D node name under $Neighbors.[br]
## East = +X, West = -X, South = +Z, North = -Z.[br]
## Used by [ExplorationLevel] to auto-detect map-edge tiles (no neighbor in a direction = map border).
const DIRECTION_RAYS: Dictionary = {
	"east": "s",
	"west": "W",
	"south": "S",
	"north": "N",
}


#region: --- Methods ---
## Returns all the neighbouring tiles within a given height range.
## [param height] The maximum height difference to consider for neighbors.
## [returns] An array of neighboring Node3D objects (typically TacticsTiles).
func get_all_neighbors(height: float) -> Array[Node3D]:
	var neighbors: Array[Node3D] = []
	for ray: RayCast3D in $Neighbors.get_children() as Array[RayCast3D]:
		ray.force_raycast_update()
		var obj: Node3D = ray.get_collider()
		if obj and abs(obj.global_position.y - get_parent().global_position.y) <= height:
			neighbors.append(obj)
	return neighbors


func has_neighbor_in_direction(direction: String) -> bool:
	var ray_name: String = DIRECTION_RAYS.get(direction, "")
	if ray_name.is_empty():
		return true
	var ray: RayCast3D = $Neighbors.get_node(ray_name)
	ray.force_raycast_update()
	return ray.get_collider() != null


func get_object_above() -> Object:
	$Above.force_raycast_update()
	return $Above.get_collider()
#endregion
