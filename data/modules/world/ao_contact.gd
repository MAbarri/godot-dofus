class_name AOContactOverlay
extends MeshInstance3D

static var material: ShaderMaterial

const _SHADER: Shader = preload("res://data/shaders/ao_contact.gdshader")


static func get_material() -> ShaderMaterial:
	return material


func _init() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 16384.0
	custom_aabb = AABB(Vector3(-2048.0, -2048.0, -2048.0), Vector3(4096.0, 4096.0, 4096.0))
	var mat := ShaderMaterial.new()
	material = mat
	mat.shader = _SHADER
	mat.render_priority = 8
	material_override = mat


func _ready() -> void:
	var tree: SceneTree = get_tree()
	if tree and tree.root and not tree.root.size_changed.is_connected(_sync_resolution):
		tree.root.size_changed.connect(_sync_resolution)
	_sync_resolution()


func _exit_tree() -> void:
	if material == material_override:
		material = null


func _sync_resolution() -> void:
	if material == null:
		return
	var size: Vector2i = DisplayServer.window_get_size()
	if size.x < 1 or size.y < 1:
		return
	material.set_shader_parameter("inv_res", Vector2(1.0 / float(size.x), 1.0 / float(size.y)))
