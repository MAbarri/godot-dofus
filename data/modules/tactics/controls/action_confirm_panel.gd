class_name ActionConfirmPanel
extends PanelContainer

signal confirmed(kind: int, tile: TacticsTile)
signal cancelled

const KIND_MOVE: int = 0
const KIND_CAST: int = 1
const KIND_SURRENDER: int = 2

var kind: int = KIND_MOVE
var tile: TacticsTile = null
var _armed: bool = false
var _title: Label = null
var _confirm_btn: Button = null
var _cancel_btn: Button = null


func _ready() -> void:
	visible = false
	z_index = 50
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	_build()


func _process(_delta: float) -> void:
	if not visible or _armed:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	_armed = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _confirm_btn:
		_confirm_btn.disabled = false
		_confirm_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	if _cancel_btn:
		_cancel_btn.disabled = false
		_cancel_btn.mouse_filter = Control.MOUSE_FILTER_STOP


func is_open() -> bool:
	return visible


func open(action_kind: int, action_tile: TacticsTile, screen_pos: Vector2) -> void:
	kind = action_kind
	tile = action_tile
	if _title:
		if action_kind == KIND_SURRENDER:
			_title.text = "Surrender?"
		elif action_kind == KIND_CAST:
			_title.text = "Cast here?"
		else:
			_title.text = "Move here?"
	visible = true
	set_process(true)
	_armed = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _confirm_btn:
		_confirm_btn.disabled = true
		_confirm_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _cancel_btn:
		_cancel_btn.disabled = true
		_cancel_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_sizes()
	call_deferred("_place_at", screen_pos)


func close() -> void:
	visible = false
	set_process(false)
	_armed = false
	tile = null
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build() -> void:
	for child: Node in get_children():
		child.queue_free()
	var pad: MarginContainer = MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	add_child(pad)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	pad.add_child(col)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	_confirm_btn = Button.new()
	_confirm_btn.text = "Confirm"
	_confirm_btn.pressed.connect(_on_confirm)
	row.add_child(_confirm_btn)
	_cancel_btn = Button.new()
	_cancel_btn.text = "Cancel"
	_cancel_btn.pressed.connect(_on_cancel)
	row.add_child(_cancel_btn)


func _apply_sizes() -> void:
	if _title:
		_title.add_theme_font_size_override("font_size", TacticsControls.ui_font(14))
	if _confirm_btn:
		_confirm_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(96, 36))
		_confirm_btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	if _cancel_btn:
		_cancel_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(96, 36))
		_cancel_btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))


func _place_at(screen_pos: Vector2) -> void:
	if not visible:
		return
	reset_size()
	var panel_size: Vector2 = size
	if panel_size.x < 8.0 or panel_size.y < 8.0:
		panel_size = get_combined_minimum_size()
	var view: Vector2 = get_viewport_rect().size
	var hud_top: float = view.y - TacticsControls.hud_clearance(view.y)
	var pos: Vector2 = screen_pos + Vector2(-panel_size.x * 0.5, -panel_size.y - 36.0)
	if pos.y < 12.0:
		pos.y = screen_pos.y + 36.0
	pos.x = clampf(pos.x, 12.0, view.x - panel_size.x - 12.0)
	pos.y = clampf(pos.y, 12.0, hud_top - panel_size.y - 12.0)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = pos


func _on_confirm() -> void:
	if not _armed:
		return
	if kind != KIND_SURRENDER and tile == null:
		return
	var action_kind: int = kind
	var action_tile: TacticsTile = tile
	close()
	confirmed.emit(action_kind, action_tile)


func _on_cancel() -> void:
	if not _armed:
		return
	close()
	cancelled.emit()
