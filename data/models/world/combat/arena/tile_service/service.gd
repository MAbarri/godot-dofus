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
		
		_static_body.configure_tile() # Initialize tile (raycast, hover, state)
		_static_body.set_process(true) # Enable _process() for the tile
		
		tiles_obj.add_child(_static_body) # Add configured StaticBody3D back to tiles_obj
#endregion
