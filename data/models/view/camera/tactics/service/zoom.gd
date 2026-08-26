class_name TacticsCameraZoomService
extends RefCounted
## Service class for handling camera zoom in tactical view

const DELTA_SMOOTHING: int = 10
const TARGETING_ZOOM_DELTA: float = 20.0

var res: TacticsCameraResource
var _targeting_zoom_applied: bool = false


func _init(_res: TacticsCameraResource) -> void:
	res = _res


func zoom_camera(zoom_increment: float, persist: bool = true) -> void:
	res.target_fov = clamp(res.target_fov + zoom_increment, res.min_zoom, res.max_zoom)
	_sync_user_zoom_from_fov(persist)


func persist_user_zoom() -> void:
	_sync_user_zoom_from_fov(true)


func apply_zoom_smoothing(camera: TacticsCamera, delta: float) -> void:
	if res.current_fov != res.target_fov:
		res.current_fov = lerp(res.current_fov, res.target_fov, (res.zoom_smoothness * DELTA_SMOOTHING) * delta)
		camera.cam_node.fov = res.current_fov


func reset_cam_zoom(cam_node: Camera3D, camera: TacticsCamera) -> void:
	res.target_fov = TacticsConfig.view.default_t_cam_zoom
	var tween: Tween = camera.create_tween()
	tween.tween_property(cam_node, "fov", res.target_fov, res.zoom_duration).set_trans(Tween.TRANS_SINE)


func zoom_out_for_targeting(delta_fov: float) -> void:
	if _targeting_zoom_applied:
		return
	_targeting_zoom_applied = true
	res.target_fov = clamp(res.get_effective_fov() + delta_fov, res.min_zoom, res.max_zoom)


func restore_baseline_zoom() -> void:
	_targeting_zoom_applied = false
	res.target_fov = res.get_effective_fov()


func _sync_user_zoom_from_fov(persist: bool) -> void:
	var base: float = res.get_baseline_fov()
	if base <= 0.001:
		return
	var fov: float = res.target_fov
	if _targeting_zoom_applied:
		fov = maxf(res.min_zoom, fov - TARGETING_ZOOM_DELTA)
	var ratio: float = fov / base
	if TacticsCameraResource.is_exploration:
		res.user_zoom_explore = ratio
	else:
		res.user_zoom_combat = ratio
	if persist:
		res.save_user_zoom()
