class_name ExplorationMusic
extends Node

const TRACKS: Array[String] = [
	"res://assets/soundtracks/capital-1.mp3",
	"res://assets/soundtracks/capital-2.mp3",
	"res://assets/soundtracks/capital-3.mp3",
]
const FADE_SEC: float = 1.5
const SILENT_DB: float = -80.0

var _player: AudioStreamPlayer
var _streams: Array[AudioStream] = []
var _index: int = 0
var _active: bool = false
var _switching: bool = false
var _tween: Tween = null
var _fade_gen: int = 0


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
	_player.finished.connect(_on_track_finished)
	add_child(_player)
	for path: String in TRACKS:
		if not ResourceLoader.exists(path):
			push_error("ExplorationMusic: missing %s" % path)
			continue
		var stream: AudioStream = load(path) as AudioStream
		if stream is AudioStreamMP3:
			(stream as AudioStreamMP3).loop = false
		_streams.append(stream)


func start() -> void:
	if _active:
		return
	_active = true
	if _player.playing:
		await _fade_to(0.0)
		return
	await _play_current()


func stop() -> void:
	if not _active:
		return
	_active = false
	_switching = false
	await _fade_to(SILENT_DB)
	if _active:
		return
	_player.stop()


func _process(_delta: float) -> void:
	if not _active or _switching or not _player.playing or _player.stream == null:
		return
	if _streams.is_empty():
		return
	var length: float = _player.stream.get_length()
	if length <= FADE_SEC * 2.0:
		return
	if length - _player.get_playback_position() <= FADE_SEC:
		_advance()


func _advance() -> void:
	if _switching or not _active or _streams.is_empty():
		return
	_switching = true
	await _fade_to(SILENT_DB)
	if not _active:
		_switching = false
		return
	_player.stop()
	_index = (_index + 1) % _streams.size()
	await _play_current()
	_switching = false


func _on_track_finished() -> void:
	if not _active or _switching or _streams.is_empty():
		return
	_index = (_index + 1) % _streams.size()
	_play_current()


func _play_current() -> void:
	if _streams.is_empty():
		return
	_index = _index % _streams.size()
	_player.stream = _streams[_index]
	_player.volume_db = SILENT_DB
	_player.play()
	await _fade_to(0.0)


func _fade_to(target_db: float) -> void:
	_kill_tween()
	_fade_gen += 1
	var gen: int = _fade_gen
	_tween = create_tween()
	_tween.tween_property(_player, "volume_db", target_db, FADE_SEC)
	await get_tree().create_timer(FADE_SEC).timeout
	if gen != _fade_gen:
		return
	_tween = null


func _kill_tween() -> void:
	if _tween != null and is_instance_valid(_tween):
		_tween.kill()
	_tween = null
