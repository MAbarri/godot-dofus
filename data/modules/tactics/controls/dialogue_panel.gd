class_name DialoguePanel
extends PanelContainer

signal dialogue_finished(reward_item_path: String)

const MARGIN_LANDSCAPE: float = 80.0
const MARGIN_PORTRAIT: float = 16.0
const GAP_ABOVE_HUD: float = 12.0

var _pages: Array[String] = []
var _page_index: int = 0
var _speaker: String = ""
var _reward_item_path: String = ""
var _title_label: Label = null
var _body_label: Label = null
var _continue_btn: Button = null
var _built: bool = false


func _ready() -> void:
	_reposition()
	get_tree().root.size_changed.connect(_reposition)


func _reposition() -> void:
	var win_size: Vector2i = DisplayServer.window_get_size()
	var is_portrait: bool = win_size.y > win_size.x
	var bar_h: float = TacticsControls.HUD_HEIGHT_LANDSCAPE
	if is_portrait:
		bar_h = floor(win_size.y * TacticsControls.HUD_HEIGHT_PORTRAIT_RATIO)
	var margin: float = MARGIN_PORTRAIT if is_portrait else MARGIN_LANDSCAPE
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = margin
	offset_top = margin
	offset_right = -margin
	offset_bottom = -(bar_h + GAP_ABOVE_HUD)


func open(data: Dictionary) -> void:
	_speaker = str(data.get("name", "NPC"))
	_reward_item_path = str(data.get("reward_item", ""))
	_pages.clear()
	var raw: Variant = data.get("dialogue", [])
	if raw is Array:
		for line: Variant in raw:
			_pages.append(str(line))
	if _pages.is_empty():
		_pages.append("...")
	_page_index = 0
	if not _built:
		_build()
		_built = true
	_refresh()
	_reposition()
	visible = true


func close() -> void:
	visible = false


func _build() -> void:
	for child: Node in get_children():
		child.queue_free()

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(margin)

	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(col)

	var title: Label = Label.new()
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	col.add_child(title)
	_title_label = title

	_body_label = Label.new()
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_font_size_override("font_size", 16)
	col.add_child(_body_label)

	_continue_btn = Button.new()
	_continue_btn.text = "Continue"
	_continue_btn.custom_minimum_size = Vector2(160, 44)
	_continue_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_continue_btn.pressed.connect(_on_continue_pressed)
	col.add_child(_continue_btn)


func _refresh() -> void:
	if _title_label:
		_title_label.text = _speaker
	if _body_label:
		_body_label.text = _pages[_page_index]
	if _continue_btn:
		_continue_btn.text = "Continue"


func _on_continue_pressed() -> void:
	_page_index += 1
	if _page_index >= _pages.size():
		var reward: String = _reward_item_path
		close()
		dialogue_finished.emit(reward)
		return
	_refresh()
