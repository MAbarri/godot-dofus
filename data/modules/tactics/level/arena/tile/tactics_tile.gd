class_name TacticsTile
extends StaticBody3D
## Handles tiles, hover colors, tile state, pathfinding.
## 
## This is ultimately a module, as it is programatically appended onto every tile by way of the TacticsTileService.
## Dependencies: [TacticsTileService] [br]
## Used by: [TacticsArena]

#region: --- Props ---
## Resource for tile raycasting
var tile_raycast: Resource = load("res://data/modules/tactics/level/arena/tile/raycast/tile_raycasting.tscn")

## Whether the tile is reachable
var reachable: bool = false:
	set(value):
		if reachable == value:
			return
		reachable = value
		_refresh_overlay()
## Whether the tile is attackable
var attackable: bool = false:
	set(value):
		if attackable == value:
			return
		attackable = value
		_refresh_overlay()
## Whether the tile is being hovered over
var hover: bool = false:
	set(value):
		if hover == value:
			return
		hover = value
		_refresh_overlay()
var aoe_preview: bool = false:
	set(value):
		if aoe_preview == value:
			return
		aoe_preview = value
		_refresh_overlay()

## Pathfinding starting point.[br]Used by [TacticsArena]
var pf_root: TacticsTile
## The distance to cover.[br]Used by [TacticsArena]
var pf_distance: float

## Material for hover state
var hover_mat: StandardMaterial3D = TacticsConfig.mat_color.hover
## Material for reachable state
var reachable_mat: StandardMaterial3D = TacticsConfig.mat_color.reachable
## Material for hover and reachable state
var hover_reachable_mat: StandardMaterial3D = TacticsConfig.mat_color.reachable_hover
## Material for attackable state
var attackable_mat: StandardMaterial3D = TacticsConfig.mat_color.attackable
## Material for hover and attackable state
var hover_attackable_mat: StandardMaterial3D = TacticsConfig.mat_color.hover_attackable
var aoe_preview_mat: StandardMaterial3D = TacticsConfig.mat_color.aoe_preview
#endregion

#region: --- Processing ---
func _ready() -> void:
	set_process(false)
	_refresh_overlay()


func _refresh_overlay() -> void:
	var tile: MeshInstance3D = get_node_or_null("Tile") as MeshInstance3D
	if not tile:
		return
	tile.visible = attackable or reachable or hover or aoe_preview
	if hover:
		if reachable:
			tile.material_override = hover_reachable_mat
		elif attackable:
			tile.material_override = hover_attackable_mat
		else:
			tile.material_override = hover_mat
	elif aoe_preview:
		tile.material_override = aoe_preview_mat
	elif reachable:
		tile.material_override = reachable_mat
	elif attackable:
		tile.material_override = attackable_mat
#endregion

#region: --- Methods ---
# Getters
## Returns all 4 directly adjacent tiles
func get_neighbors(height: float) -> Array:
	var neighbors: Array = []
	for n: Node3D in $RayCasting.get_all_neighbors(height):
		var tile: TacticsTile = n as TacticsTile
		if tile and not blocks_edge_to(tile):
			neighbors.append(tile)
	return neighbors


## Returns any collider directly (<=1m) above
func get_tile_occupier() -> Object:
	return $RayCasting.get_object_above()


## Return whether target tile is occupied
func is_taken() -> bool:
	return get_tile_occupier() != null


# Setters
## Resets the tile's markers (pf_root, pf_distance, reachable, attackable)
func reset_markers() -> void:
	pf_root = null
	pf_distance = 0
	reachable = false
	attackable = false
	aoe_preview = false


## Initializes tile (disable hover, instantiate raycast & reset state)
func configure_tile() -> void:
	hover = false
	var instance: Node = tile_raycast.instantiate()
	add_child(instance)
	reset_markers()
	set_process(false)
	_refresh_overlay()


func blocks_edge_to(other: TacticsTile) -> bool:
	if other == null:
		return false
	var dir: String = _compass_toward(other)
	if _has_blocked_dir(dir):
		return true
	return other._has_blocked_dir(_opposite_dir(dir))


func _has_blocked_dir(dir: String) -> bool:
	var blocked: Variant = get_meta("blocked_edges", PackedStringArray())
	if blocked is PackedStringArray:
		return (blocked as PackedStringArray).has(dir)
	if blocked is Array:
		return dir in blocked
	return false


func _compass_toward(other: TacticsTile) -> String:
	var d: Vector3 = other.global_position - global_position
	if absf(d.x) >= absf(d.z):
		return "east" if d.x >= 0.0 else "west"
	return "south" if d.z >= 0.0 else "north"


func _opposite_dir(dir: String) -> String:
	match dir:
		"north":
			return "south"
		"south":
			return "north"
		"east":
			return "west"
		_:
			return "east"
#endregion
