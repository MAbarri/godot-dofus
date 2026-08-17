class_name TacticsPawnSprite
extends Sprite3D

const IDLE_COLS: int = 2
const RUN_COL0: int = 2
const IDLE_FPS: float = 2.0
const RUN_FPS: float = 2.0

var animator: AnimationNodeStateMachinePlayback = null
var curr_frame: int = 0

var _strip: bool = false
var _anim_t: float = 0.0
var _was_running: bool = false

@onready var animation_tree: AnimationTree = $AnimationTree


func setup(stats: Stats, expertise: String) -> void:
	var playback: AnimationNodeStateMachinePlayback = animation_tree["parameters/playback"]
	if playback is AnimationNodeStateMachinePlayback:
		animator = playback
	else:
		push_error("Expected AnimationNodeStateMachinePlayback, but got " + str(typeof(playback)))
		return
	animator.start("IDLE")
	animation_tree.active = true
	texture = load(stats.sprite) as Texture2D
	_configure_sheet()


func _configure_sheet() -> void:
	if texture == null:
		hframes = 1
		vframes = 2
		_strip = false
		return
	var cell: int = texture.get_height() / 2
	if cell <= 0:
		cell = 128
	vframes = 2
	hframes = maxi(1, int(texture.get_width() / cell))
	_strip = hframes >= 6
	curr_frame = 0
	frame = 0


func start_animator(move_direction: Vector3, is_jumping: bool) -> void:
	if move_direction == Vector3.ZERO:
		animator.travel("IDLE")
	elif is_jumping:
		animator.travel("JUMP")


func advance_frames(delta: float, running: bool) -> void:
	if not _strip:
		curr_frame = 0
		return
	if running != _was_running:
		_anim_t = 0.0
		_was_running = running
	var fps: float = RUN_FPS if running else IDLE_FPS
	var start: int = RUN_COL0 if running else 0
	var count: int = (hframes - RUN_COL0) if running else mini(IDLE_COLS, hframes)
	if count <= 0:
		curr_frame = 0
		return
	_anim_t += delta * fps
	curr_frame = start + (int(_anim_t) % count)


func rotate_sprite(_global_basis: Basis) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
		return
	var camera_forward: Vector3 = -cam.global_basis.z
	var scalar: float = _global_basis.z.dot(camera_forward)
	flip_h = _global_basis.x.dot(camera_forward) > 0
	var row: int = -1
	if _strip:
		if scalar > 0.306:
			row = 1
		elif scalar < -0.306:
			row = 0
	else:
		if scalar < -0.306:
			row = 0
		elif scalar > 0.306:
			row = 1
	if row < 0:
		return
	frame = row * hframes + curr_frame


func adjust_to_center(pawn: TacticsPawn) -> bool:
	if pawn.get_tile() and not pawn.res.is_moving:
		pawn.global_position = pawn.get_tile().global_position
		return true
	return false
