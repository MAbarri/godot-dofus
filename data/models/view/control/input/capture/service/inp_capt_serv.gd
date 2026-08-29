class_name InputCaptureService
extends RefCounted

var res: InputCaptureResource
var _touches: Dictionary = {}
var _pinch_dist: float = 0.0
var _used_magnify: bool = false
var _last_pinch_msec: int = 0

const FL_ROT_SPEED_DIVIDER: float = 0.25
const PINCH_FOV_SCALE: float = 40.0
const MAGNIFY_HOLD_MS: int = 250
const STALE_PINCH_MS: int = 500


func _init(_res: InputCaptureResource) -> void:
	res = _res


func process_input(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture:
		_begin_pinch()
		_used_magnify = true
		if TacticsCamera.serv:
			TacticsCamera.serv.zoom.zoom_camera((1.0 - (event as InputEventMagnifyGesture).factor) * PINCH_FOV_SCALE, false)
		return
	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
	if event is InputEventMouseButton:
		if event.pressed:
			if event.is_action("camera_free_look"):
				res.free_look_pressed = true
				if not TacticsCameraResource.is_rotating:
					TacticsCameraResource.in_free_look = true
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				TacticsCamera.serv.zoom.zoom_camera(-TacticsCameraResource.zoom_speed)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				TacticsCamera.serv.zoom.zoom_camera(TacticsCameraResource.zoom_speed)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if _touches.size() >= 2:
					pass
				else:
					if TacticsCameraResource.is_pinching:
						_stop_pinch(false)
					TacticsCameraResource.lmb_held = true
					TacticsCameraResource.drag_travel = 0.0
					TacticsCameraResource.is_dragging = false
					TacticsCameraResource.drag_just_ended = false
		else:
			if event.is_action_released("camera_free_look"):
				res.free_look_pressed = false
			if event.button_index == MOUSE_BUTTON_LEFT:
				if TacticsCameraResource.is_dragging:
					TacticsCameraResource.drag_just_ended = true
				TacticsCameraResource.lmb_held = false
				TacticsCameraResource.is_dragging = false
				TacticsCameraResource.drag_delta = Vector2.ZERO
	if event is InputEventMouseMotion:
		# free_look motion capture
		if TacticsCameraResource.in_free_look:
			TacticsCameraResource.twist_input = -event.relative.x * (FL_ROT_SPEED_DIVIDER * TacticsCameraResource.rot_speed)
			TacticsCameraResource.pitch_input = -event.relative.y * (FL_ROT_SPEED_DIVIDER * TacticsCameraResource.rot_speed)
		# drag-pan motion capture: accumulate delta once threshold is crossed
		if TacticsCameraResource.lmb_held and not TacticsCameraResource.in_free_look and not TacticsCameraResource.is_pinching:
			TacticsCameraResource.drag_travel += event.relative.length()
			if TacticsCameraResource.drag_travel >= TacticsCameraResource.DRAG_THRESHOLD:
				TacticsCameraResource.is_dragging = true
			if TacticsCameraResource.is_dragging:
				TacticsCameraResource.drag_delta += event.relative
	elif event is InputEventKey:
		# ----- KEYS -----
		if event.pressed:
			if event.is_action_pressed("camera_rotate_left"):
				if not TacticsCameraResource.in_free_look:
					TacticsCameraResource.y_rot += -90
			elif event.is_action_pressed("camera_rotate_right"):
				if not TacticsCameraResource.in_free_look:
					TacticsCameraResource.y_rot += 90
			# camera pan direction (WASD)
			for action: StringName in res.CAMERA_PAN_KEYS:
				if event.is_action(action):
					res.cam_direction = Input.get_vector(
							"camera_left", "camera_right", 
							"camera_forward", "camera_backwards")
					return
		# Handle key releases
		else:
			# camera pan direction (WASD)
			for action: StringName in res.CAMERA_PAN_KEYS:
				if event.is_action_released(action):
					# Recalculate cam_direction after key release
					res.cam_direction = Input.get_vector("camera_left", "camera_right", "camera_forward", "camera_backwards")
					return
	elif event is InputEventJoypadMotion:
		# --- JOYSTICKS ---
		# camera pan direction (left joystick)
		if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			res.left_stick_x = Input.get_joy_axis(0, JoyAxis.JOY_AXIS_LEFT_X)
			res.left_stick_y = Input.get_joy_axis(0, JoyAxis.JOY_AXIS_LEFT_Y)
			
			# Calculate the magnitude of the joystick input
			var magnitude: float = Vector2(res.left_stick_x, res.left_stick_y).length()
			if magnitude > res.CONTROLLER_DEADZONE:
				res.cam_direction = Vector2(res.left_stick_x, res.left_stick_y)
			else:
				res.cam_direction = Vector2.ZERO
		# camera free look direction (right joystick)
		if event.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
			if abs(event.axis_value) > res.CONTROLLER_DEADZONE:
				res.right_stick_x = -Input.get_joy_axis(0, JoyAxis.JOY_AXIS_RIGHT_X)
				res.right_stick_y = Input.get_joy_axis(0, JoyAxis.JOY_AXIS_RIGHT_Y)
			elif abs(event.axis_value) < res.CONTROLLER_DEADZONE:
				res.right_stick_x = 0.0
				res.right_stick_y = 0.0
	elif event is InputEventJoypadButton:
		if event.pressed:
			pass
		else:
			pass


func sync_pointer_state() -> void:
	_end_pinch_if_idle()
	if TacticsCameraResource.is_pinching:
		TacticsCameraResource.lmb_held = false
		TacticsCameraResource.is_dragging = false
		TacticsCameraResource.drag_delta = Vector2.ZERO
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		TacticsCameraResource.lmb_held = false
		TacticsCameraResource.is_dragging = false
		TacticsCameraResource.drag_delta = Vector2.ZERO


func _begin_pinch() -> void:
	_last_pinch_msec = Time.get_ticks_msec()
	var was_pinching: bool = TacticsCameraResource.is_pinching
	TacticsCameraResource.is_pinching = true
	TacticsCameraResource.is_dragging = false
	TacticsCameraResource.lmb_held = false
	if not was_pinching:
		TacticsCameraResource.drag_just_ended = true


func _stop_pinch(eat_click: bool) -> void:
	var was_pinching: bool = TacticsCameraResource.is_pinching
	if was_pinching and TacticsCamera.serv:
		TacticsCamera.serv.zoom.persist_user_zoom()
	TacticsCameraResource.is_pinching = false
	_pinch_dist = 0.0
	_used_magnify = false
	if was_pinching:
		TacticsCameraResource.drag_just_ended = eat_click


func _end_pinch_if_idle() -> void:
	if not TacticsCameraResource.is_pinching:
		return
	var idle_ms: int = Time.get_ticks_msec() - _last_pinch_msec
	if _touches.size() >= 2:
		if idle_ms < STALE_PINCH_MS:
			return
		_touches.clear()
		_stop_pinch(true)
		return
	if _used_magnify and idle_ms < MAGNIFY_HOLD_MS:
		return
	_stop_pinch(_touches.size() > 0)


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	_last_pinch_msec = Time.get_ticks_msec()
	if event.pressed:
		_touches[event.index] = event.position
	else:
		_touches.erase(event.index)
	if _touches.size() >= 2:
		_begin_pinch()
		_pinch_dist = _touch_distance()
	else:
		if TacticsCameraResource.is_pinching:
			_stop_pinch(true)


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	_last_pinch_msec = Time.get_ticks_msec()
	if _touches.has(event.index):
		_touches[event.index] = event.position
	if _used_magnify or _touches.size() < 2 or _pinch_dist <= 0.001:
		return
	_begin_pinch()
	var dist: float = _touch_distance()
	var factor: float = dist / _pinch_dist
	_pinch_dist = dist
	if TacticsCamera.serv:
		TacticsCamera.serv.zoom.zoom_camera((1.0 - factor) * PINCH_FOV_SCALE, false)


func _touch_distance() -> float:
	if _touches.size() < 2:
		return 0.0
	var pts: Array = _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


func handle_input(_event: InputEvent) -> void:
	pass


func project_mouse_position(collision_mask: int, is_joystick: bool, input_capture: InputCapture) -> CollisionObject3D:
	if !res:
		return
	var camera: Camera3D = input_capture.get_viewport().get_camera_3d()
	res.mouse_position = input_capture.get_viewport().get_mouse_position()
	var pointer_origin: Vector2 = res.mouse_position if not is_joystick else input_capture.get_viewport().size / 2
	
	var from: Vector3 = camera.project_ray_origin(pointer_origin)
	var to: Vector3 = from + camera.project_ray_normal(pointer_origin) * res.RAY_LENGTH
	
	if DebugLog.visual_debug:
		draw_debug_ray(from, to, input_capture.debug_ray_mesh, input_capture)
	
	var ray_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, collision_mask, [])
	var collider: CollisionObject3D = input_capture.get_world_3d().direct_space_state.intersect_ray(ray_query).get("collider")
	
	return collider


func setup_debug_ray(parent: Node3D) -> MeshInstance3D:
	var debug_ray_mesh: MeshInstance3D = MeshInstance3D.new()
	var mesh: ImmediateMesh = ImmediateMesh.new()
	debug_ray_mesh.mesh = mesh
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color.YELLOW
	material.vertex_color_use_as_albedo = true
	debug_ray_mesh.material_override = material
	parent.add_child(debug_ray_mesh)
	return debug_ray_mesh


func draw_debug_ray(from: Vector3, to: Vector3, debug_ray_mesh: MeshInstance3D, parent: Node3D) -> void:
	var mesh: ImmediateMesh = debug_ray_mesh.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(parent.to_local(from))
	mesh.surface_add_vertex(parent.to_local(to))
	mesh.surface_end()
