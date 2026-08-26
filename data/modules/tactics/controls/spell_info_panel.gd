class_name SpellInfoPanel
extends PanelContainer

var _title: Label = null
var _body: Label = null
var _close_btn: Button = null


func _ready() -> void:
	visible = false
	z_index = 50
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	clip_contents = true
	_build()


func is_open() -> bool:
	return visible


func open_text(title_text: String, body_text: String, screen_pos: Vector2) -> void:
	if _title:
		_title.text = title_text
	if _body:
		_body.text = body_text
	visible = true
	_apply_sizes()
	call_deferred("_place_at", screen_pos)


func close() -> void:
	visible = false


func _build() -> void:
	for child: Node in get_children():
		child.queue_free()
	var pad: MarginContainer = MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	pad.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pad.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	add_child(pad)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pad.add_child(col)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	col.add_child(_title)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_color_override("font_color", Color(0.86, 0.86, 0.88))
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	col.add_child(_body)
	_close_btn = Button.new()
	_close_btn.text = "Close"
	_close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close_btn.pressed.connect(close)
	col.add_child(_close_btn)


func _panel_width() -> float:
	return 280.0 if TacticsControls.is_portrait_layout() else 220.0


func _apply_sizes() -> void:
	var portrait: bool = TacticsControls.is_portrait_layout()
	var width: float = _panel_width()
	custom_minimum_size = Vector2(width, 0)
	size = Vector2(width, 0)
	if _title:
		_title.add_theme_font_size_override("font_size", 18 if portrait else 16)
	if _body:
		_body.add_theme_font_size_override("font_size", 14 if portrait else 13)
	if _close_btn:
		_close_btn.custom_minimum_size = Vector2(96, 36 if portrait else 32)
		_close_btn.add_theme_font_size_override("font_size", 14 if portrait else 13)


func _place_at(screen_pos: Vector2) -> void:
	if not visible:
		return
	var width: float = _panel_width()
	custom_minimum_size = Vector2(width, 0)
	size = Vector2(width, 0)
	reset_size()
	var panel_h: float = maxf(get_combined_minimum_size().y, size.y)
	var panel_size: Vector2 = Vector2(width, panel_h)
	size = panel_size
	var view: Vector2 = get_viewport_rect().size
	var hud_top: float = view.y - TacticsControls.hud_clearance(view.y)
	var pos: Vector2 = screen_pos + Vector2(-panel_size.x * 0.5, -panel_size.y - 16.0)
	if pos.y < 12.0:
		pos.y = minf(screen_pos.y + 16.0, hud_top - panel_size.y - 12.0)
	pos.x = clampf(pos.x, 12.0, view.x - panel_size.x - 12.0)
	pos.y = clampf(pos.y, 12.0, hud_top - panel_size.y - 12.0)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 0.0
	anchor_bottom = 0.0
	offset_left = pos.x
	offset_top = pos.y
	offset_right = pos.x + panel_size.x
	offset_bottom = pos.y + panel_size.y
