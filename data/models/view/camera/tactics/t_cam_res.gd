class_name TacticsCameraResource
extends Resource
## Attributes & signals of the tactics camera.

## Emitted when camera movement is requested
signal called_move_camera
## Emitted when free look is activated
signal called_free_look
## Emitted when camera rotation is requested
signal called_rotate_camera

#region Movement
@export_category("Movement")
## Movement speed of the camera
@export_range(1, 100) var move_speed: int
## Rotation speed of the camera
static var rot_speed: float = 1.0
## Rotation speed setting, converted to rot_speed
@export_range(1, 100) var rotation_speed: int = 10:
	set(val):
		rotation_speed = val
		rot_speed = float(val) / 10.0
## Smoothing factor for camera movement
@export_range(0.01, 1) var smoothing: float = 0.1
## Target velocity for camera movement
var target_velocity: Vector3 = Vector3.ZERO
## Target node for camera to focus on
var target: Node3D = null:
	set(val):
		target = val
		DebugLog.debug_nospam("cam", val) # Log target change
#endregion

#region Zoom
@export_category("Zoom")
static var zoom_speed: float
## Speed of camera zoom
@export_range(0.01, 1) var camera_zoom_speed: float = 0.5:
	set(val):
		zoom_speed = float(val)
## Smoothness of zoom transition
@export_range(0.01, 1) var zoom_smoothness: float = 0.1
## Duration of zoom transition
@export_range(0.01, 1) var zoom_duration: float = 0.5
## Minimum zoom level (closest)
@export_range(0.1, 50) var min_zoom: float = 1.0
## Maximum zoom level (farthest)
@export_range(10.0, 100.0) var max_zoom: float = 10.0
## Current Field of View
var current_fov: float = 50.0
## Target Field of View for smooth transition
var target_fov: float = 50.0
## Base FOV captured from Camera3D at startup (design-time value, never changed)
var base_fov: float = 0.0
## Multiplier applied to base_fov in landscape mode (0.5 = 50% more zoomed in)
@export_range(0.3, 1.0) var landscape_zoom_factor: float = 0.5
## Multiplier applied to base_fov in portrait mode (1 = no extra zoom, lower = closer)
@export_range(0.3, 1.0) var portrait_zoom_factor: float = 0.82
## Extra FOV multiplier in combat (1 = orientation baseline, higher = more zoomed out)
@export_range(1.0, 2.5) var combat_zoom_factor: float = 1.2
## Extra FOV multiplier while exploring (1 = same as combat, higher = more zoomed out)
@export_range(1.0, 2.5) var exploration_zoom_factor: float = 1.7
## Tracks last known orientation so resize events that don't flip orientation
## don't reset the player's manual scroll-zoom
static var is_portrait: bool = true
static var is_exploration: bool = true
var user_zoom_explore: float = 1.0
var user_zoom_combat: float = 1.0
static var is_pinching: bool = false
const ZOOM_PREFS_PATH: String = "user://camera_zoom.json"
#endregion

#region Panning
@export_category("Panning")
## Radius of the boundary for camera movement
@export var boundary_radius: float = 10.0
## Center point of the boundary
var boundary_center: Vector3 = Vector3.ZERO
## Speed of mouse-controlled drag panning.[br]
## Scales [code]event.relative[/code] pixel deltas into camera-space movement.
## Tune this in the Inspector; 0.015 is a good starting point.
@export_range(0.001, 0.1) var drag_pan_speed: float = 0.015
## Speed of joystick-controlled panning
@export_range(0.01, 1.0) var joy_pan_speed: float = 0.5
## Delay before panning starts
const PANNING_DELAY: float = 0.05
## Timer to track panning delay
var panning_timer: float = 0.0
## True while the user is holding LMB and has moved past the drag threshold.
## Suppresses [method focus_on_target] and bypasses the [member target] guard in
## [method move_camera] so the manual drag pan can proceed.
static var is_dragging: bool = false
## True from the moment LMB is pressed until it is released, even before the
## drag threshold is reached.  Used to detect a completed drag and suppress the
## resulting [code]ui_accept[/code] event.
static var lmb_held: bool = false
## Accumulated mouse-motion delta while [member is_dragging] is true.
## Reset to zero each frame after being consumed by the panning service.
static var drag_delta: Vector2 = Vector2.ZERO
## Pixel distance the mouse must travel while LMB is held before drag-pan
## activates (prevents micro-movements during a normal click from panning).
const DRAG_THRESHOLD: float = 6.0
## Total pixel distance traveled since LMB was pressed; used to detect drags.
static var drag_travel: float = 0.0
## Set to true on the frame LMB is released after a real drag occurred.
## Consumed (cleared to false) by [ExplorationLevel] / [SelectionService] to
## suppress the [code]ui_accept[/code] gameplay action that would otherwise fire.
static var drag_just_ended: bool = false
#endregion

#region Rotation
@export_category("Rotation")
## Duration of snapping to nearest quadrant
@export_range(0.1, 10) var quad_snap_duration: float = 0.2
## Flag to indicate if camera is snapping to quadrant
var is_snapping_to_quad: bool = false:
	set(val):
		is_snapping_to_quad = val
		DebugLog.debug_nospam("quad_snap", val) # Log quadrant snap state
## Flag to indicate if camera is rotating
static var is_rotating: bool = false:
	set(val):
		is_rotating = val
		DebugLog.debug_nospam("cam_rotating", val) # Log rotation state
## Vertical pitch rotation
static var x_rot: int = -30
@export var vertical_rot: int = -30:
	set(val):
		vertical_rot = val
		x_rot = val
## Horizontal twist rotation
static var y_rot: int = -45
@export var horizontal_rot: int = -45:
	set(val):
		horizontal_rot = val
		y_rot = val
## Roll rotation
@export var z_rot: int
## Current mouse position
var mouse_pos: Vector2
## Flag to indicate if camera is in free look mode
static var in_free_look: bool:
	set(val):
		in_free_look = val
		DebugLog.debug_nospam("in_free_look", val) # Log free look state
## Timer for free look mode
var free_look_timer: float = 0.0
## Timeout for free look mode
const FREE_LOOK_TIMEOUT: float = 0.05
## Input for twisting rotation
static var twist_input: float
## Input for pitch rotation
static var pitch_input: float
## Size of the viewport
var viewport_size: Vector2i
#endregion

#region Signals
## Emits signal to move camera
func move_camera(h: float, v: float, joystick: bool, delta: float) -> void:
	called_move_camera.emit(h, v, joystick, delta)


## Emits signal to rotate camera
func rotate_camera(delta: float, twist: float = 0.0) -> void:
	called_rotate_camera.emit(delta, twist)


## Emits signal for free look mode
func free_look(delta: float) -> void:
	called_free_look.emit(delta)


## Returns true if [code]ui_accept[/code] was just pressed AND no click-drag
## just ended on this frame.[br]
## Use this everywhere gameplay code would otherwise call
## [code]Input.is_action_just_pressed("ui_accept")[/code] so that releasing LMB
## after a camera drag does not accidentally trigger tile selection or pawn moves.
static func accept_pressed() -> bool:
	if is_pinching:
		return false
	if drag_just_ended:
		drag_just_ended = false
		return false
	return Input.is_action_just_released("ui_accept")


func get_user_zoom() -> float:
	if is_exploration:
		return user_zoom_explore
	return user_zoom_combat


func get_effective_fov() -> float:
	return clampf(get_baseline_fov() * get_user_zoom(), min_zoom, max_zoom)


func load_user_zoom() -> void:
	if not FileAccess.file_exists(ZOOM_PREFS_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ZOOM_PREFS_PATH))
	if parsed is Dictionary:
		user_zoom_explore = maxf(0.2, float(parsed.get("explore", 1.0)))
		user_zoom_combat = maxf(0.2, float(parsed.get("combat", 1.0)))


func save_user_zoom() -> void:
	var file: FileAccess = FileAccess.open(ZOOM_PREFS_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({
			"explore": user_zoom_explore,
			"combat": user_zoom_combat,
		}))


func get_baseline_fov() -> float:
	var fov: float = base_fov
	if is_portrait:
		fov *= portrait_zoom_factor
	else:
		fov *= landscape_zoom_factor
	if is_exploration:
		fov *= exploration_zoom_factor
	else:
		fov *= combat_zoom_factor
	return clampf(fov, min_zoom, max_zoom)
#endregion
