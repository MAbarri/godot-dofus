class_name SpellInfoPanel
extends PanelContainer

var _pad: MarginContainer = null
var _col: VBoxContainer = null
var _title: Label = null
var _body: Label = null
var _close_btn: Button = null


func _ready() -> void:
	visible = false
	z_index = 50
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	clip_contents = false
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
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
	_pad = MarginContainer.new()
	_pad.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pad.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	add_child(_pad)
	_col = VBoxContainer.new()
	_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_pad.add_child(_col)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_col.add_child(_title)
	_body = Label.new()
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body.add_theme_color_override("font_color", Color(0.86, 0.86, 0.88))
	_body.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_col.add_child(_body)
	_close_btn = Button.new()
	_close_btn.text = "Close"
	_close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close_btn.pressed.connect(close)
	_col.add_child(_close_btn)


func _apply_sizes() -> void:
	var portrait: bool = TacticsControls.is_portrait_layout()
	var s: float = TacticsControls.ui_scale()
	if _pad:
		_pad.add_theme_constant_override("margin_left", 16 if portrait else int(round(12.0 * s)))
		_pad.add_theme_constant_override("margin_right", 16 if portrait else int(round(12.0 * s)))
		_pad.add_theme_constant_override("margin_top", 12 if portrait else int(round(10.0 * s)))
		_pad.add_theme_constant_override("margin_bottom", 12 if portrait else int(round(10.0 * s)))
	if _col:
		_col.add_theme_constant_override("separation", 10 if portrait else int(round(8.0 * s)))
	if _title:
		_title.add_theme_font_size_override("font_size", 26 if portrait else TacticsControls.ui_font(16))
	if _body:
		_body.add_theme_font_size_override("font_size", 20 if portrait else TacticsControls.ui_font(13))
	if _close_btn:
		_close_btn.custom_minimum_size = Vector2(108 if portrait else 96.0 * s, 40 if portrait else 32.0 * s)
		_close_btn.add_theme_font_size_override("font_size", 18 if portrait else TacticsControls.ui_font(13))


func _place_at(screen_pos: Vector2) -> void:
	if not visible:
		return
	var portrait: bool = TacticsControls.is_portrait_layout()
	var s: float = TacticsControls.ui_scale()
	var max_w: float = 340.0 if portrait else 220.0 * s
	var pad_x: float = 32.0 if portrait else 24.0 * s
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_body.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title.custom_minimum_size = Vector2.ZERO
	_body.custom_minimum_size = Vector2.ZERO
	var needed: float = maxf(_title.get_minimum_size().x, _body.get_minimum_size().x)
	needed = maxf(needed, _close_btn.get_combined_minimum_size().x)
	var inner_w: float = needed
	if needed + pad_x > max_w:
		inner_w = max_w - pad_x
		_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_title.custom_minimum_size = Vector2(inner_w, 0)
		_body.custom_minimum_size = Vector2(inner_w, 0)
		_title.size = Vector2(inner_w, 0)
		_body.size = Vector2(inner_w, 0)
	var width: float = inner_w + pad_x
	custom_minimum_size = Vector2.ZERO
	size = Vector2.ZERO
	reset_size()
	var min_size: Vector2 = get_combined_minimum_size()
	var panel_size: Vector2 = Vector2(maxf(width, min_size.x), min_size.y)
	size = panel_size
	var view: Vector2 = get_viewport_rect().size
	var hud_top: float = view.y - TacticsControls.hud_clearance(view.y)
	var pos: Vector2 = screen_pos + Vector2(-panel_size.x * 0.5, -panel_size.y - 16.0)
	if pos.y < 12.0:
		pos.y = minf(screen_pos.y + 16.0, hud_top - panel_size.y - 12.0)
	pos.x = clampf(pos.x, 12.0, view.x - panel_size.x - 12.0)
	pos.y = clampf(pos.y, 12.0, hud_top - panel_size.y - 12.0)
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 0.0
	anchor_bottom = 0.0
	offset_left = pos.x
	offset_top = pos.y
	offset_right = pos.x + panel_size.x
	offset_bottom = pos.y + panel_size.y
