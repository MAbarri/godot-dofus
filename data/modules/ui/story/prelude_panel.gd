class_name PreludePanel
extends Control

signal finished

const INTRO_PATH: String = "res://data/models/world/story/intro_ship.json"
const MUSIC_PATH: String = "res://assets/soundtracks/road-to-capital.mp3"
const MIN_LOADING_SEC: float = 0.7
const TYPE_CPS: float = 38.0
const EXIT_FADE_SEC: float = 1.2
const SKIP_FADE_SEC: float = 0.4
const EXIT_DIM_ALPHA: float = 0.82

var _beats: Array[Dictionary] = []
var _index: int = 0
var _playing: bool = false
var _closing: bool = false
var _typing: bool = false
var _type_tween: Tween = null
var _music_tween: Tween = null

@onready var _loading: CanvasLayer = %LoadingScreen
@onready var _loading_dim: ColorRect = %Dim
@onready var _scene: Control = %PreludeScene
@onready var _image: TextureRect = %BeatImage
@onready var _dialogue: Control = %DialoguePanel
@onready var _speaker: Label = %SpeakerLabel
@onready var _body: Label = %BodyLabel
@onready var _continue: Button = %ContinueBtn
@onready var _skip: Button = %SkipBtn
@onready var _loading_label: Label = %LoadingLabel
@onready var _music: AudioStreamPlayer = %Music


func _ready() -> void:
	visible = false
	_loading.visible = false
	_scene.visible = false
	_continue.pressed.connect(_on_continue_pressed)
	_skip.pressed.connect(_on_skip_pressed)
	get_tree().root.size_changed.connect(_layout)
	_layout()


func play() -> void:
	if _playing:
		return
	_playing = true
	_closing = false
	_index = 0
	_continue.disabled = false
	_skip.disabled = false
	_dialogue.visible = true
	visible = true
	_scene.visible = false
	_show_loading(1.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	await _prepare()
	if _closing:
		return
	_loading.visible = false
	if _beats.is_empty():
		await _end(0.0)
		return
	_scene.visible = true
	_play_music()
	_show_beat()
	_layout()
	_continue.grab_focus()


func _prepare() -> void:
	var started: int = Time.get_ticks_msec()
	_beats.clear()
	if not FileAccess.file_exists(INTRO_PATH):
		push_error("PreludePanel: missing %s" % INTRO_PATH)
		return
	var file: FileAccess = FileAccess.open(INTRO_PATH, FileAccess.READ)
	if file == null:
		push_error("PreludePanel: could not open %s" % INTRO_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary and parsed.get("beats") is Array:
		for entry: Variant in parsed["beats"]:
			if entry is Dictionary:
				_beats.append(entry)
				var image_path: String = str(entry.get("image", ""))
				if image_path != "" and ResourceLoader.exists(image_path):
					ResourceLoader.load(image_path)
	if ResourceLoader.exists(MUSIC_PATH):
		ResourceLoader.load(MUSIC_PATH)
	await get_tree().process_frame
	var elapsed: float = float(Time.get_ticks_msec() - started) / 1000.0
	if elapsed < MIN_LOADING_SEC:
		await get_tree().create_timer(MIN_LOADING_SEC - elapsed).timeout


func _show_beat() -> void:
	if _index < 0 or _index >= _beats.size():
		return
	var beat: Dictionary = _beats[_index]
	_speaker.text = str(beat.get("speaker", ""))
	_image.texture = _texture_for(str(beat.get("image", "")))
	_start_typewriter(str(beat.get("text", "")))


func _start_typewriter(text: String) -> void:
	_kill_typewriter()
	_body.text = text
	_body.visible_ratio = 0.0
	if text.is_empty():
		_typing = false
		_body.visible_ratio = 1.0
		return
	_typing = true
	var duration: float = maxf(float(text.length()) / TYPE_CPS, 0.2)
	_type_tween = create_tween()
	_type_tween.tween_property(_body, "visible_ratio", 1.0, duration)
	_type_tween.finished.connect(_on_typewriter_finished)


func _on_typewriter_finished() -> void:
	_typing = false
	_body.visible_ratio = 1.0


func _finish_typewriter() -> void:
	_kill_typewriter()
	_typing = false
	_body.visible_ratio = 1.0


func _kill_typewriter() -> void:
	if _type_tween != null and is_instance_valid(_type_tween):
		_type_tween.kill()
	_type_tween = null


func _play_music() -> void:
	_stop_music()
	if not ResourceLoader.exists(MUSIC_PATH):
		push_error("PreludePanel: missing %s" % MUSIC_PATH)
		return
	var stream: AudioStream = load(MUSIC_PATH) as AudioStream
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	_music.stream = stream
	_music.volume_db = 0.0
	_music.play()


func _fade_music(duration: float) -> void:
	if _music_tween != null and is_instance_valid(_music_tween):
		_music_tween.kill()
	_music_tween = null
	if not _music.playing or duration <= 0.0:
		_stop_music()
		return
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", -80.0, duration)
	await _music_tween.finished
	_music_tween = null
	_stop_music()


func _stop_music() -> void:
	if _music_tween != null and is_instance_valid(_music_tween):
		_music_tween.kill()
	_music_tween = null
	if _music.playing:
		_music.stop()
	_music.stream = null
	_music.volume_db = 0.0


func _show_loading(dim_alpha: float) -> void:
	_loading_dim.color = Color(0.05, 0.04, 0.03, dim_alpha)
	_loading_label.text = "Loading..."
	_loading.visible = true


func _texture_for(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		return null
	if path.find("/actor/") == -1:
		return tex
	var cell: float = float(tex.get_height()) / 2.0
	if cell <= 0.0:
		return tex
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = Rect2(0.0, 0.0, cell, cell)
	return atlas


func _on_continue_pressed() -> void:
	if _closing:
		return
	if _typing:
		_finish_typewriter()
		return
	_index += 1
	if _index >= _beats.size():
		_end(EXIT_FADE_SEC)
		return
	_show_beat()


func _on_skip_pressed() -> void:
	if _closing:
		return
	_end(SKIP_FADE_SEC)


func _end(fade_sec: float) -> void:
	if _closing:
		return
	_closing = true
	_kill_typewriter()
	_typing = false
	_continue.disabled = true
	_skip.disabled = true
	_dialogue.visible = false
	if not _beats.is_empty():
		_scene.visible = true
	_show_loading(EXIT_DIM_ALPHA if not _beats.is_empty() else 1.0)
	await _fade_music(fade_sec)
	await get_tree().process_frame
	finished.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_stop_music()
	_playing = false
	_beats.clear()
	_continue.disabled = false
	_skip.disabled = false
	_dialogue.visible = true
	visible = false
	_loading.visible = false
	_scene.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _layout() -> void:
	if not is_node_ready() or _dialogue == null:
		return
	var win: Vector2i = DisplayServer.window_get_size()
	var portrait: bool = win.y > win.x
	if portrait:
		_dialogue.anchor_left = 0.04
		_dialogue.anchor_top = 0.55
		_dialogue.anchor_right = 0.96
		_dialogue.anchor_bottom = 0.97
	else:
		_dialogue.anchor_left = 0.08
		_dialogue.anchor_top = 0.62
		_dialogue.anchor_right = 0.92
		_dialogue.anchor_bottom = 0.96
	_dialogue.offset_left = 0.0
	_dialogue.offset_top = 0.0
	_dialogue.offset_right = 0.0
	_dialogue.offset_bottom = 0.0
	_speaker.add_theme_font_size_override("font_size", TacticsControls.ui_font(22))
	_body.add_theme_font_size_override("font_size", TacticsControls.ui_font(18))
	_continue.custom_minimum_size = TacticsControls.ui_size(Vector2(180, 44))
	_continue.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	_skip.custom_minimum_size = TacticsControls.ui_size(Vector2(120, 44))
	_skip.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	_loading_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(28))
