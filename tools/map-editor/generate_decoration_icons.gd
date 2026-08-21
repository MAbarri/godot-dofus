extends SceneTree

const PACK := "kaykit_dungeon"
const PACK_DIR := "res://assets/models/kaykit_dungeon/"
const ICON_SIZE := 128


func _initialize() -> void:
	var file: FileAccess = FileAccess.open("res://tools/map-editor/decoration_models.json", FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	var entries: Array = []
	for item: Variant in parsed:
		var entry: Dictionary = item
		if str(entry.get("pack", "")) == PACK:
			entries.append(entry)
	var runner: Node = IconRunner.new()
	runner.setup(entries)
	root.add_child(runner)
	print("Rendering %d KayKit Dungeon icons…" % entries.size())


class IconRunner extends Node:
	var _entries: Array = []
	var _index: int = 0
	var _wait: int = 0
	var _stage: String = "idle"
	var _vp: SubViewport
	var _holder: Node3D
	var _cam: Camera3D
	var _ok: int = 0
	var _fail: int = 0

	func setup(entries: Array) -> void:
		_entries = entries

	func _ready() -> void:
		_vp = SubViewport.new()
		_vp.size = Vector2i(ICON_SIZE, ICON_SIZE)
		_vp.transparent_bg = true
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_vp.own_world_3d = true
		_vp.msaa_3d = Viewport.MSAA_4X
		add_child(_vp)
		_holder = Node3D.new()
		_vp.add_child(_holder)
		_cam = Camera3D.new()
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.current = true
		_vp.add_child(_cam)
		var light: DirectionalLight3D = DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-48, 40, 0)
		light.light_energy = 1.35
		light.shadow_enabled = false
		_vp.add_child(light)
		var fill: DirectionalLight3D = DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-20, -130, 0)
		fill.light_energy = 0.35
		fill.shadow_enabled = false
		_vp.add_child(fill)
		var we: WorldEnvironment = WorldEnvironment.new()
		var env: Environment = Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0, 0, 0, 0)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.65, 0.66, 0.7)
		env.ambient_light_energy = 0.55
		we.environment = env
		_vp.add_child(we)
		var preview: TextureRect = TextureRect.new()
		preview.texture = _vp.get_texture()
		preview.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		add_child(preview)
		DisplayServer.window_set_size(Vector2i(ICON_SIZE, ICON_SIZE))

	func _process(_dt: float) -> void:
		if _index >= _entries.size():
			print("KayKit icons: %d ok, %d fail" % [_ok, _fail])
			get_tree().quit(0 if _fail == 0 else 1)
			return
		if _stage == "idle":
			_spawn()
			_wait = 0
			_stage = "settle"
			return
		_wait += 1
		if _stage == "settle" and _wait >= 2:
			if _holder.get_child_count() > 0:
				_frame_camera(_holder.get_child(0))
			_wait = 0
			_stage = "draw"
			return
		if _stage == "draw" and _wait >= 2:
			RenderingServer.force_draw()
			_capture()
			_index += 1
			_stage = "idle"

	func _clear_holder() -> void:
		for child: Node in _holder.get_children():
			_holder.remove_child(child)
			child.free()

	func _spawn() -> void:
		_clear_holder()
		if _index >= _entries.size():
			return
		var entry: Dictionary = _entries[_index]
		var model_id: String = str(entry.get("id", ""))
		var path: String = "%s%s.glb" % [PACK_DIR, model_id]
		if not ResourceLoader.exists(path):
			push_error("missing %s" % path)
			_fail += 1
			_index += 1
			_spawn()
			return
		var packed: PackedScene = load(path)
		_holder.add_child(packed.instantiate())

	func _frame_camera(node: Node) -> void:
		var aabb: AABB = _visual_aabb(node, Transform3D.IDENTITY)
		if aabb.size.length() < 0.001:
			aabb = AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0))
		var center: Vector3 = aabb.get_center()
		var longest: float = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
		_cam.size = longest * 1.45
		var dir: Vector3 = Vector3(0.72, 0.9, 1.0).normalized()
		var from: Vector3 = center + dir * maxf(longest, 0.5) * 3.0
		_cam.look_at_from_position(from, center, Vector3.UP)

	func _visual_aabb(node: Node, parent_xf: Transform3D) -> AABB:
		var xf: Transform3D = parent_xf
		if node is Node3D:
			xf = parent_xf * (node as Node3D).transform
		var result: AABB = AABB()
		var has: bool = false
		if node is VisualInstance3D:
			result = xf * (node as VisualInstance3D).get_aabb()
			has = result.size.length() > 0.0
		for c: Node in node.get_children():
			var child_aabb: AABB = _visual_aabb(c, xf)
			if child_aabb.size.length() > 0.0:
				if has:
					result = result.merge(child_aabb)
				else:
					result = child_aabb
					has = true
		return result

	func _capture() -> void:
		var entry: Dictionary = _entries[_index]
		var out_path: String = "res://tools/map-editor/%s" % str(entry.get("icon", ""))
		var tex: ViewportTexture = _vp.get_texture()
		var img: Image = tex.get_image()
		if img == null:
			_fail += 1
			push_error("no image for %s" % out_path)
			return
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		var err: Error = img.save_png(ProjectSettings.globalize_path(out_path))
		if err != OK:
			_fail += 1
			push_error("save failed %s err=%s" % [out_path, err])
		else:
			_ok += 1
			if _ok % 25 == 0 or _ok == _entries.size():
				print("  %d / %d" % [_ok, _entries.size()])
