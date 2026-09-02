class_name DecorationMeshCache
extends RefCounted

static var _surfaces_by_key: Dictionary = {}


static func get_surfaces(model_path: String, flatten_y: float = 0.0) -> Array:
	var key: String = "%s|%.3f" % [model_path, flatten_y]
	if _surfaces_by_key.has(key):
		return _surfaces_by_key[key] as Array
	var surfaces: Array = _extract_surfaces(model_path, flatten_y)
	_surfaces_by_key[key] = surfaces
	return surfaces


static func get_primary_surfaces(model_path: String, flatten_y: float = 0.0) -> Array:
	var all_surfaces: Array = get_surfaces(model_path, flatten_y)
	if all_surfaces.size() <= 1:
		return all_surfaces
	var best: Dictionary = all_surfaces[0]
	var best_vol: float = float(best.get("volume", 0.0))
	for i: int in range(1, all_surfaces.size()):
		var surf: Dictionary = all_surfaces[i]
		var vol: float = float(surf.get("volume", 0.0))
		if vol > best_vol:
			best = surf
			best_vol = vol
	return [best]


static func _extract_surfaces(model_path: String, flatten_y: float) -> Array:
	var surfaces: Array = []
	if not ResourceLoader.exists(model_path):
		return surfaces
	var packed: PackedScene = load(model_path) as PackedScene
	if packed == null:
		return surfaces
	var root: Node = packed.instantiate()
	var root_3d: Node3D = null
	if root is Node3D:
		root_3d = root as Node3D
		if flatten_y != 0.0:
			_flatten_root(root_3d, flatten_y)
	_collect_surfaces(root, root_3d, surfaces)
	root.free()
	return surfaces


static func _flatten_root(root: Node3D, flatten_y: float) -> void:
	for child: Node in root.get_children():
		if child is Node3D:
			var node: Node3D = child as Node3D
			node.position = node.position + Vector3(0.0, flatten_y, 0.0)


static func _collect_surfaces(node: Node, root: Node3D, surfaces: Array) -> void:
	if node is MeshInstance3D and root != null:
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance.mesh != null:
			var xform: Transform3D = _local_xform(mesh_instance, root)
			var aabb: AABB = mesh_instance.mesh.get_aabb()
			var volume: float = absf(aabb.size.x * aabb.size.y * aabb.size.z * xform.basis.determinant())
			var material: Material = mesh_instance.material_override
			if material == null:
				material = mesh_instance.get_active_material(0)
			surfaces.append({
				"mesh": mesh_instance.mesh,
				"material": material,
				"xform": xform,
				"volume": volume,
			})
	for child: Node in node.get_children():
		_collect_surfaces(child, root, surfaces)


static func _local_xform(node: Node3D, root: Node3D) -> Transform3D:
	var xform: Transform3D = node.transform
	var current: Node = node.get_parent()
	while current != null and current != root:
		if current is Node3D:
			xform = (current as Node3D).transform * xform
		current = current.get_parent()
	return xform
