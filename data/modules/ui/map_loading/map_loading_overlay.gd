class_name MapLoadingOverlay
extends CanvasLayer

const FADE_SEC: float = 0.28

var _bar_tween: Tween = null
var _fade_tween: Tween = null

@onready var _root: Control = $Root
@onready var _blur: TextureRect = $Root/Blur
@onready var _label: Label = $Root/Center/Column/Label
@onready var _bar: ProgressBar = $Root/Center/Column/Bar


func _ready() -> void:
	visible = false
	layer = 70
	_root.modulate.a = 1.0
	get_tree().root.size_changed.connect(_layout)
	_layout()


func present() -> void:
	_kill_tweens()
	visible = false
	_root.modulate.a = 1.0
	_bar.value = 0.0
	_layout()
	await RenderingServer.frame_post_draw
	var vp_tex: ViewportTexture = get_viewport().get_texture()
	if vp_tex != null:
		var img: Image = vp_tex.get_image()
		if img != null and img.get_width() > 0:
			_blur.texture = ImageTexture.create_from_image(img)
	visible = true
	set_progress(0.12, 0.12)
	await RenderingServer.frame_post_draw


func set_progress(value: float, duration: float = 0.1) -> void:
	_kill_bar_tween()
	var target: float = clampf(value, 0.0, 1.0)
	if duration <= 0.0:
		_bar.value = target
		return
	_bar_tween = create_tween()
	_bar_tween.tween_property(_bar, "value", target, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func dismiss() -> void:
	_kill_bar_tween()
	_bar.value = 1.0
	_fade_tween = create_tween()
	_fade_tween.tween_property(_root, "modulate:a", 0.0, FADE_SEC)
	await _fade_tween.finished
	_fade_tween = null
	visible = false
	_blur.texture = null
	_root.modulate.a = 1.0
	_bar.value = 0.0


func _layout() -> void:
	if not is_node_ready():
		return
	_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(22))
	_bar.custom_minimum_size = TacticsControls.ui_size(Vector2(280, 18))


func _kill_tweens() -> void:
	_kill_bar_tween()
	if _fade_tween != null and is_instance_valid(_fade_tween):
		_fade_tween.kill()
	_fade_tween = null


func _kill_bar_tween() -> void:
	if _bar_tween != null and is_instance_valid(_bar_tween):
		_bar_tween.kill()
	_bar_tween = null
