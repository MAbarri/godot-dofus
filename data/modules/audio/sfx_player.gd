class_name SfxPlayer
extends Node

const UI_CLICKS: Array[String] = [
	"res://assets/sfx/ui/click1.ogg",
	"res://assets/sfx/ui/click2.ogg",
	"res://assets/sfx/ui/click3.ogg",
	"res://assets/sfx/ui/click4.ogg",
	"res://assets/sfx/ui/click5.ogg",
]
const FOOTSTEPS: Array[String] = [
	"res://assets/sfx/footsteps/footstep00.ogg",
	"res://assets/sfx/footsteps/footstep01.ogg",
	"res://assets/sfx/footsteps/footstep02.ogg",
	"res://assets/sfx/footsteps/footstep03.ogg",
	"res://assets/sfx/footsteps/footstep04.ogg",
	"res://assets/sfx/footsteps/footstep05.ogg",
	"res://assets/sfx/footsteps/footstep06.ogg",
	"res://assets/sfx/footsteps/footstep07.ogg",
	"res://assets/sfx/footsteps/footstep08.ogg",
	"res://assets/sfx/footsteps/footstep09.ogg",
]
const SLASH_SFX: String = "res://assets/sfx/combat/sword_slash.wav"
const POOL_SIZE: int = 8
const STEP_GAP_MSEC: int = 280
const UI_VOLUME_DB: float = -8.0
const STEP_VOLUME_DB: float = -6.0
const SLASH_VOLUME_DB: float = -4.0

static var instance: SfxPlayer

var _ui_streams: Array[AudioStream] = []
var _step_streams: Array[AudioStream] = []
var _slash_stream: AudioStream = null
var _pool: Array[AudioStreamPlayer] = []
var _pool_i: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _last_step_msec: int = 0
var _last_step_i: int = -1
var _last_click_i: int = -1


func _ready() -> void:
	instance = self
	_rng.randomize()
	_ui_streams = _load_streams(UI_CLICKS)
	_step_streams = _load_streams(FOOTSTEPS)
	var slash_loaded: Array[AudioStream] = _load_streams([SLASH_SFX])
	_slash_stream = slash_loaded[0] if not slash_loaded.is_empty() else null
	var bus: String = _resolve_bus("SFX")
	while _pool.size() < POOL_SIZE:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = bus
		add_child(player)
		_pool.append(player)
	get_tree().node_added.connect(_on_node_added)
	_hook_tree(get_tree().root)


func _exit_tree() -> void:
	if instance == self:
		instance = null


static func play_ui_click() -> void:
	if instance:
		instance._play_from(instance._ui_streams, UI_VOLUME_DB, 0.98, 1.02, true)


static func play_footstep() -> void:
	if instance:
		instance._play_footstep()


static func play_slash() -> void:
	if instance:
		instance._play_stream(instance._slash_stream, SLASH_VOLUME_DB, 0.97, 1.03)


func _play_footstep() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_step_msec < STEP_GAP_MSEC:
		return
	_last_step_msec = now
	_play_from(_step_streams, STEP_VOLUME_DB, 0.94, 1.06, false)


func _play_from(streams: Array[AudioStream], volume_db: float, pitch_min: float, pitch_max: float, is_click: bool) -> void:
	if streams.is_empty() or _pool.is_empty():
		return
	var idx: int = _rng.randi_range(0, streams.size() - 1)
	if streams.size() > 1:
		var last: int = _last_click_i if is_click else _last_step_i
		if idx == last:
			idx = (idx + 1) % streams.size()
	if is_click:
		_last_click_i = idx
	else:
		_last_step_i = idx
	_play_stream(streams[idx], volume_db, pitch_min, pitch_max)


func _play_stream(stream: AudioStream, volume_db: float, pitch_min: float, pitch_max: float) -> void:
	if stream == null or _pool.is_empty():
		return
	var player: AudioStreamPlayer = _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	player.stop()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = _rng.randf_range(pitch_min, pitch_max)
	player.play()


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		_hook_button(node as BaseButton)


func _hook_tree(node: Node) -> void:
	if node is BaseButton:
		_hook_button(node as BaseButton)
	for child: Node in node.get_children():
		_hook_tree(child)


func _hook_button(btn: BaseButton) -> void:
	if btn.get_meta("sfx_click_hooked", false):
		return
	btn.set_meta("sfx_click_hooked", true)
	btn.pressed.connect(play_ui_click)


func _load_streams(paths: Array[String]) -> Array[AudioStream]:
	var loaded: Array[AudioStream] = []
	for path: String in paths:
		if not ResourceLoader.exists(path):
			push_error("SfxPlayer: missing %s" % path)
			continue
		var stream: AudioStream = load(path) as AudioStream
		if stream:
			loaded.append(stream)
	return loaded


func _resolve_bus(bus_name: String) -> String:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return bus_name
	return "Master"
