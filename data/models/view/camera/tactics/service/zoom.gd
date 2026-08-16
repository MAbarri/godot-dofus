class_name TacticsCameraZoomService
extends RefCounted
## Service class for handling camera zoom in tactical view

const DELTA_SMOOTHING: int = 10

var res: TacticsCameraResource
var _targeting_zoom_applied: bool = false


func _init(_res: TacticsCameraResource) -> void:
	res = _res


## Adjust the target FOV for zooming
func zoom_camera(zoom_increment: float) -> void:
	res.target_fov = clamp(res.target_fov + zoom_increment, res.min_zoom, res.max_zoom)


## Smoothly interpolate current FOV to target FOV
func apply_zoom_smoothing(camera: TacticsCamera, delta: float) -> void:
	if res.current_fov != res.target_fov:
		res.current_fov = lerp(res.current_fov, res.target_fov, (res.zoom_smoothness * DELTA_SMOOTHING) * delta)
		camera.cam_node.fov = res.current_fov


## Reset camera zoom to default value
func reset_cam_zoom(cam_node: Camera3D, camera: TacticsCamera) -> void:
	res.target_fov = TacticsConfig.view.default_t_cam_zoom
	
	var tween: Tween = camera.create_tween()
	tween.tween_property(cam_node, "fov", res.target_fov, res.zoom_duration).set_trans(Tween.TRANS_SINE)


## Smoothly zoom out by [param delta_fov] FOV units (positive = zoom out / wider),
## clamped to [member TacticsCameraResource.max_zoom].
## Used when entering spell-targeting mode so the player can see potential targets.
func zoom_out_for_targeting(delta_fov: float) -> void:
	if _targeting_zoom_applied:
		return
	_targeting_zoom_applied = true
	res.target_fov = clamp(res.target_fov + delta_fov, res.min_zoom, res.max_zoom)


## Restore target_fov to the orientation-correct baseline (portrait = base_fov,
## landscape = base_fov * LANDSCAPE_ZOOM_FACTOR). Smooth lerp is handled by the
## existing apply_zoom_smoothing() call each frame — no tween needed.
func restore_baseline_zoom() -> void:
	_targeting_zoom_applied = false
	var fov: float = res.base_fov if TacticsCameraResource.is_portrait \
		else res.base_fov * TacticsCameraResource.LANDSCAPE_ZOOM_FACTOR
	res.target_fov = fov
