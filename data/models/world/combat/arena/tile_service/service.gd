class_name TacticsTileService
extends Node3D
## Helper for everything Tile related

## The [TacticsTile] script we append to each tile after conversion
const TILE_SRC: String = "res://data/modules/tactics/level/arena/tile/tactics_tile.gd"

## Converts child MeshInstance3D nodes into StaticBody3D nodes with TacticsTile script
## [param tiles_obj] The Node3D containing tile MeshInstance3D children to convert
static func tiles_into_staticbodies(tiles_obj: Node3D) -> void:
	# This function transforms 'Tiles' into the following structure:
	#	> Tiles:                          > Tiles:
	#		> Tile1                           > StaticBody3D (tile.gd):
	#		> Tile2                               > Tile1
	#		...                                   > CollisionShape3D
	#		> TileN   -- TRANSFORM INTO ->    > StaticBody2 (tile.gd):
	#											  > Tile2
	#											  > CollisionShape3D
	#												...
	# Useful for configuring walkable tiles as efficiently as possible
	for _t: MeshInstance3D in tiles_obj.get_children():
		_t.create_trimesh_collision() # Create StaticBody3D child with collision
		var _static_body: StaticBody3D = _t.get_child(0) # Get the created StaticBody3D
		_static_body.set_position(_t.get_position()) # Set StaticBody3D position
		
		# Transfer any editor-assigned groups (e.g. "spawn_default", "transition_east")
		# from the original mesh onto the resulting StaticBody3D, so exploration maps
		# can mark spawn points & map-transition tiles without extra scripting.
		for _group: StringName in _t.get_groups():
			_static_body.add_to_group(_group)
		
		# Transfer any metadata too (e.g. a mob tile's roster data, set via set_meta on
		# the source mesh by ProceduralTacticsArena) -- groups can only carry plain
		# strings, metadata is how structured per-tile data survives this conversion.
		for _meta_key: StringName in _t.get_meta_list():
			_static_body.set_meta(_meta_key, _t.get_meta(_meta_key))
		
		_t.set_position(Vector3.ZERO) # Reset MeshInstance3D position
		_t.set_name("Tile") # Rename MeshInstance3D to "Tile"
		_t.remove_child(_static_body) # Remove StaticBody3D from MeshInstance3D
		tiles_obj.remove_child(_t) # Remove MeshInstance3D from tiles_obj
		_static_body.add_child(_t) # Add MeshInstance3D as child of StaticBody3D
		_static_body.set_script(load(TILE_SRC)) # Attach TacticsTile script to StaticBody3D
		
		_static_body.configure_tile()
		_replace_with_box_collision(_static_body)
		_static_body.set_process(false)
		
		tiles_obj.add_child(_static_body)


static func _replace_with_box_collision(body: StaticBody3D) -> void:
	var mesh_inst: MeshInstance3D = body.get_node_or_null("Tile") as MeshInstance3D
	if mesh_inst == null or mesh_inst.mesh == null:
		return
	var col: CollisionShape3D = null
	for child: Node in body.get_children():
		if child is CollisionShape3D:
			col = child
			break
	if col == null:
		return
	var aabb: AABB = mesh_inst.mesh.get_aabb()
	var size: Vector3 = Vector3(maxf(aabb.size.x, 0.98), 8.0, maxf(aabb.size.z, 0.98))
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	col.shape = box
	var top_y: float = aabb.position.y + aabb.size.y + 0.2
	col.position = Vector3(aabb.get_center().x, top_y - size.y * 0.5, aabb.get_center().z)
