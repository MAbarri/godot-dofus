extends SceneTree

func _initialize() -> void:
	var shader: Shader = load("res://data/shaders/ao_contact.gdshader")
	if shader == null:
		printerr("FAIL  ao_contact.gdshader failed to load")
		quit(1)
		return
	var overlay_script: GDScript = load("res://data/modules/world/ao_contact.gd")
	var overlay: MeshInstance3D = overlay_script.new() as MeshInstance3D
	root.add_child(overlay)
	if overlay.material_override == null:
		printerr("FAIL  overlay material_override missing")
		quit(1)
		return
	if overlay.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		printerr("FAIL  overlay must not cast shadows")
		quit(1)
		return
	if overlay_script.get_material() != overlay.material_override:
		printerr("FAIL  get_material does not match overlay")
		quit(1)
		return
	print("OK  mobile AO/contact overlay")
	quit(0)
