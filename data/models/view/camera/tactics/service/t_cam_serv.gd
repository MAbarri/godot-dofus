class_name TacticsCameraService
extends RefCounted
## Service class for TacticsCamera

var res: TacticsCameraResource
var controls: TacticsControlsResource
var move: TacticsCameraMovementService
var zoom: TacticsCameraZoomService
var rotate: TacticsCameraRotationService
var pan: TacticsCameraPanningService

const DELTA_SMOOTHING: int = 10
const MIN_VEL: float = 0.01


## Initialize the service and its sub-services
func _init(_res: TacticsCameraResource, _controls: TacticsControlsResource) -> void:
	res = _res
	controls = _controls
	move = TacticsCameraMovementService.new(res, controls)
	zoom = TacticsCameraZoomService.new(res)
	rotate = TacticsCameraRotationService.new(res, controls)
	pan = TacticsCameraPanningService.new(res)


## Set up initial camera properties
func setup(camera: TacticsCamera, cam_node: Camera3D) -> void:
	if not controls:
		push_error("TacticsControls needs a ControlResource from /data/models/view/control/tactics/")
	if not res:
		push_error("TacticsCamera needs a CameraResource (T Cam) from /data/models/view/camera/tactics/")
	else:
		res.base_fov = cam_node.fov
		res.viewport_size = camera.get_viewport().size
		var win_size: Vector2i = DisplayServer.window_get_size()
		TacticsCameraResource.is_portrait = win_size.y > win_size.x
		res.load_user_zoom()
		var fov: float = res.get_effective_fov()
		res.target_fov = fov
		res.current_fov = fov
		cam_node.fov = fov
		camera.t_pivot.rotation_degrees = Vector3(float(res.x_rot), float(res.y_rot), 0.0)
		camera.p_pivot.rotation_degrees = Vector3(0.0, 0.0, float(res.z_rot))
		camera.get_tree().root.size_changed.connect(func(): _apply_orientation_zoom(cam_node))


func _apply_orientation_zoom(cam_node: Camera3D) -> void:
	var win_size: Vector2i = DisplayServer.window_get_size()
	var portrait: bool = win_size.y > win_size.x
	if portrait == TacticsCameraResource.is_portrait:
		return
	TacticsCameraResource.is_portrait = portrait
	var fov: float = res.get_effective_fov()
	res.target_fov = fov
	res.current_fov = fov
	cam_node.fov = fov


## Main processing function for camera behavior
func process(delta: float, camera: TacticsCamera) -> void:
	rotate.check_free_look_activation(delta, camera)
	
	if res.in_free_look:
		rotate.free_look(delta, camera.t_pivot, camera.p_pivot)
	elif not res.is_snapping_to_quad:
		rotate.rotate_camera(delta, camera.t_pivot, camera.p_pivot)
	
	var input_dir: Vector2 = InputCaptureResource.cam_direction
	if input_dir != Vector2.ZERO:
		pan.wasd_pan(delta, camera, input_dir)
	elif TacticsCameraResource.is_pinching:
		res.panning_timer = 0.0
	elif TacticsCameraResource.is_dragging:
		pan.drag_pan(delta, camera)
	else:
		res.panning_timer = 0.0
		move.stabilize_camera(delta, camera)
	
	if camera.velocity.length() < MIN_VEL:
		camera.velocity = Vector3.ZERO
	
	move.focus_on_target(camera)
	zoom.apply_zoom_smoothing(camera, delta)
