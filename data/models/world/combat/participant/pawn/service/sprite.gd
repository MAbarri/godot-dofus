class_name TacticsPawnSprite
extends Sprite3D

const IDLE_COLS: int = 2
const RUN_COL0: int = 2
const IDLE_FPS: float = 2.0
const RUN_FPS: float = 10.0
const HIT_DUR: float = 0.9
const HIT_SHAKE: float = 10.0

enum HitKind { DAMAGE, HEAL, SHIELD, NONE }

var animator: AnimationNodeStateMachinePlayback = null
var curr_frame: int = 0

var _strip: bool = false
var _anim_t: float = 0.0
var _was_running: bool = false
var _movement_texture: Texture2D = null
var _idle_texture: Texture2D = null
var _walk_texture: Texture2D = null
var _back_idle_texture: Texture2D = null
var _back_walk_texture: Texture2D = null
var _idle_frame_count: int = 0
var _idle_fps: float = 8.0
var _walk_frame_count: int = 0
var _walk_fps: float = 10.0
var _using_separate_idle: bool = false
var _facing_back: bool = false
var _dir_strips: bool = false
var _hit_left: float = 0.0
var _hit_elapsed: float = 0.0
var _hit_kind: HitKind = HitKind.DAMAGE

@onready var animation_tree: AnimationTree = $AnimationTree


func setup(stats: Stats, expertise: String) -> void:
	shaded = true
	var playback: AnimationNodeStateMachinePlayback = animation_tree["parameters/playback"]
	if playback is AnimationNodeStateMachinePlayback:
		animator = playback
	else:
		push_error("Expected AnimationNodeStateMachinePlayback, but got " + str(typeof(playback)))
		return
	animator.start("IDLE")
	animation_tree.active = true
	_movement_texture = _load_tex(stats.sprite)
	_idle_texture = _load_tex(stats.idle_sprite)
	_walk_texture = _load_tex(stats.walk_sprite)
	_back_idle_texture = _load_tex(stats.back_idle_sprite)
	_back_walk_texture = _load_tex(stats.back_walk_sprite)
	_idle_frame_count = stats.idle_frames
	_idle_fps = stats.idle_fps
	_walk_frame_count = stats.walk_frames
	_walk_fps = stats.walk_fps
	_dir_strips = _idle_texture != null or _walk_texture != null \
			or _back_idle_texture != null or _back_walk_texture != null
	_set_sheet(false)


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


func start_animator(is_moving: bool, is_jumping: bool) -> void:
	if is_jumping:
		animator.travel("JUMP")
	elif not is_moving:
		animator.travel("IDLE")


func advance_frames(delta: float, running: bool) -> void:
	_set_sheet(running)
	if not _strip:
		curr_frame = 0
		return
	if _dir_strips or _using_separate_idle:
		var fps: float = _walk_fps if running else _idle_fps
		_anim_t += delta * fps
		curr_frame = int(_anim_t) % maxi(hframes, 1)
		frame = curr_frame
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


func _set_sheet(running: bool) -> void:
	if _dir_strips:
		_apply_dir_sheet(running, _facing_back)
		return
	var use_idle: bool = not running and _idle_texture != null and _idle_frame_count > 0
	if texture != null and use_idle == _using_separate_idle:
		return
	_using_separate_idle = use_idle
	texture = _idle_texture if use_idle else _movement_texture
	_anim_t = 0.0
	_was_running = running
	curr_frame = 0
	frame = 0
	if use_idle:
		vframes = 1
		hframes = _idle_frame_count
		_strip = hframes > 1
	else:
		_configure_sheet()


func _apply_dir_sheet(running: bool, facing_back: bool) -> void:
	var tex: Texture2D = _dir_texture(running, facing_back)
	var configured: int = _walk_frame_count if running else _idle_frame_count
	var frames: int = _strip_frames(tex, configured)
	var state_changed: bool = running != _was_running
	if texture == tex and _using_separate_idle and not state_changed:
		return
	_using_separate_idle = true
	texture = tex
	vframes = 1
	hframes = frames
	_strip = hframes > 1
	if state_changed:
		_anim_t = 0.0
		curr_frame = 0
		frame = 0
	_was_running = running


func _dir_texture(running: bool, facing_back: bool) -> Texture2D:
	if running:
		if facing_back and _back_walk_texture:
			return _back_walk_texture
		if _walk_texture:
			return _walk_texture
		if facing_back and _back_idle_texture:
			return _back_idle_texture
		if _idle_texture:
			return _idle_texture
	else:
		if facing_back and _back_idle_texture:
			return _back_idle_texture
		if _idle_texture:
			return _idle_texture
		if facing_back and _back_walk_texture:
			return _back_walk_texture
		if _walk_texture:
			return _walk_texture
	return _movement_texture


func _strip_frames(tex: Texture2D, configured: int) -> int:
	if configured > 0:
		return configured
	if tex == null:
		return 1
	return maxi(int(tex.get_width() / maxi(tex.get_height(), 1)), 1)


func _load_tex(path: String) -> Texture2D:
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func rotate_sprite(_global_basis: Basis) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
		return
	var camera_forward: Vector3 = -cam.global_basis.z
	var scalar: float = _global_basis.z.dot(camera_forward)
	flip_h = _global_basis.x.dot(camera_forward) > 0
	if _dir_strips or _using_separate_idle:
		if scalar > 0.306:
			_facing_back = true
		elif scalar < -0.306:
			_facing_back = false
		if _dir_strips:
			_apply_dir_sheet(_was_running, _facing_back)
		frame = curr_frame
		return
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


func play_hit(kind: HitKind) -> void:
	_hit_kind = kind
	_hit_left = HIT_DUR
	_hit_elapsed = 0.0


func tick_hit_react(delta: float) -> void:
	if _hit_left <= 0.0:
		offset = Vector2.ZERO
		return
	_hit_elapsed += delta
	_hit_left = maxf(_hit_left - delta, 0.0)
	var k: float = clampf(_hit_left / HIT_DUR, 0.0, 1.0)
	modulate = modulate.lerp(_hit_color(), 0.8 * k)
	if _hit_kind == HitKind.DAMAGE:
		var amp: float = HIT_SHAKE * k
		offset = Vector2(sin(_hit_elapsed * 72.0) * amp, cos(_hit_elapsed * 54.0) * amp * 0.45)
	else:
		offset = Vector2.ZERO
	if _hit_left <= 0.0:
		offset = Vector2.ZERO


func _hit_color() -> Color:
	match _hit_kind:
		HitKind.HEAL:
			return Color(0.2, 1.0, 0.35)
		HitKind.SHIELD:
			return Color(0.72, 0.28, 1.0)
		_:
			return Color(1.0, 0.16, 0.16)
