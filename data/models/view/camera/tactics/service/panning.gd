class_name TacticsCameraPanningService
extends RefCounted
## Service class for handling camera panning in tactical view

var res: TacticsCameraResource


func _init(_res: TacticsCameraResource) -> void:
	res = _res


## Handles panning with WASD keys
func wasd_pan(delta: float, camera: TacticsCamera, input_dir: Vector2) -> void:
	var h_val: float = float(input_dir.x)
	var v_val: float = float(-input_dir.y)
	do_pan(h_val, v_val, delta, camera)


## Handles click-and-drag panning.[br]
## Converts the accumulated [member TacticsCameraResource.drag_delta] (raw screen-space
## pixel delta from [InputEventMouseMotion]) into a camera-space pan direction, then
## resets [member TacticsCameraResource.drag_delta] to zero so each frame only consumes
## the delta that arrived during that frame.
func drag_pan(delta: float, camera: TacticsCamera) -> void:
	var raw: Vector2 = TacticsCameraResource.drag_delta
	TacticsCameraResource.drag_delta = Vector2.ZERO  # consume -- next frame starts fresh
	if raw == Vector2.ZERO:
		return
	# Invert both axes so dragging feels like scrolling/panning a map:
	# drag left → camera moves right, drag up → camera moves down
	var h_val: float = -raw.x * res.drag_pan_speed
	var v_val: float = raw.y * res.drag_pan_speed
	do_pan(h_val, v_val, delta, camera)


## Executes the panning movement
func do_pan(h: float, v: float, delta: float, camera: TacticsCamera) -> bool:
	if h != 0 or v != 0:
		res.panning_timer += delta
		if res.panning_timer >= res.PANNING_DELAY:
			camera.move_camera(h, v, false, delta)
			return true
	else:
		res.panning_timer = 0.0  # Reset the timer when not panning
	return false


## Updates the viewport size if it has changed
func refresh_cam_viewport_size(camera: TacticsCamera) -> bool:
	var vp_size: Vector2i = camera.get_viewport().size
	if vp_size != res.viewport_size:
		res.viewport_size = vp_size
		return true
	else:
		return false
