class_name CloudShadowsOverlay
extends MeshInstance3D

static var material: ShaderMaterial

const _SHADER: Shader = preload("res://data/shaders/cloud_shadows.gdshader")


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
	mat.render_priority = 7
	mat.set_shader_parameter("shadow_strength", 0.0)
	mat.set_shader_parameter("uv_scale", 0.042)
	mat.set_shader_parameter("day_amount", 0.0)
	material_override = mat
	visible = false
