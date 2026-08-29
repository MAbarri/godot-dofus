class_name BattleResultsPanel
extends PanelContainer

signal closed

const GAP_ABOVE_HUD: float = 12.0
const CARD_MAX_WIDTH: float = 640.0
const PORTRAIT_SIZE: Vector2 = Vector2(32, 32)
const ICON_SIZE: Vector2 = Vector2(20, 20)


var _title_label: Label = null
var _fils_label: Label = null
var _heroes_box: VBoxContainer = null
var _enemies_box: VBoxContainer = null
var _built: bool = false


func _ready() -> void:
	_reposition()
	get_tree().root.size_changed.connect(_reposition)


func _reposition() -> void:
	var win_size: Vector2i = TacticsControls.layout_size()
	var bar_h: float = TacticsControls.hud_clearance(float(win_size.y))
	var avail_h: float = maxf(1.0, float(win_size.y) - bar_h - GAP_ABOVE_HUD)
	var center_y: float = (avail_h * 0.5) / float(win_size.y)
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = center_y
	anchor_bottom = center_y
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	offset_left = 0.0
	offset_right = 0.0
	offset_top = 0.0
	offset_bottom = 0.0
	custom_minimum_size = Vector2(minf(CARD_MAX_WIDTH, float(win_size.x) - 32.0), 0.0)


func open(summary: Dictionary) -> void:
	if not _built:
		_build()
		_built = true
	_fill(summary)
	_reposition()
	visible = true


func close() -> void:
	visible = false
	closed.emit()


func _build() -> void:
	for child: Node in get_children():
		child.queue_free()

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(22))
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title_label)
	_fils_label = Label.new()
	_fils_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	_fils_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fils_label.add_theme_color_override("font_color", Color(0.95, 0.86, 0.4))
	col.add_child(_fils_label)

	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(columns)

	var heroes_col: VBoxContainer = VBoxContainer.new()
	heroes_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heroes_col.add_theme_constant_override("separation", 4)
	heroes_col.add_child(_make_section_title("Heroes"))
	_heroes_box = VBoxContainer.new()
	_heroes_box.add_theme_constant_override("separation", 3)
	heroes_col.add_child(_heroes_box)
	columns.add_child(heroes_col)

	var enemies_col: VBoxContainer = VBoxContainer.new()
	enemies_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	enemies_col.add_theme_constant_override("separation", 4)
	enemies_col.add_child(_make_section_title("Enemies Defeated"))
	_enemies_box = VBoxContainer.new()
	_enemies_box.add_theme_constant_override("separation", 3)
	enemies_col.add_child(_enemies_box)
	columns.add_child(enemies_col)

	var close_btn: Button = Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(120, 36))
	close_btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(close)
	col.add_child(close_btn)


func _make_section_title(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", TacticsControls.ui_font(12))
	label.add_theme_color_override("font_color", Color(0.65, 0.7, 0.85))
	return label


func _fill(summary: Dictionary) -> void:
	var won: bool = bool(summary.get("player_won", false))
	_title_label.text = "Victory" if won else "Defeat"
	_title_label.add_theme_color_override(
		"font_color",
		Color(0.75, 0.9, 0.55) if won else Color(0.9, 0.5, 0.45)
	)
	var fils_gained: int = int(summary.get("fils_gained", 0))
	if _fils_label:
		_fils_label.visible = won and fils_gained > 0
		_fils_label.text = "+%d Fils" % fils_gained

	_clear_box(_heroes_box)
	var heroes: Array = summary.get("heroes", [])
	if heroes.is_empty():
		_heroes_box.add_child(_make_muted("None"))
	else:
		for entry: Variant in heroes:
			if entry is Dictionary:
				_heroes_box.add_child(_make_hero_row(entry))

	_clear_box(_enemies_box)
	var enemies: Array = summary.get("enemies", [])
	if enemies.is_empty():
		_enemies_box.add_child(_make_muted("None"))
	else:
		for entry: Variant in enemies:
			if entry is Dictionary:
				_enemies_box.add_child(_make_enemy_row(entry))


func _clear_box(box: VBoxContainer) -> void:
	for child: Node in box.get_children():
		child.queue_free()


func _make_muted(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	label.add_theme_color_override("font_color", Color(0.55, 0.55, 0.6))
	return label


func _make_hero_row(entry: Dictionary) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_make_portrait(str(entry.get("sprite", ""))))

	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	row.add_child(info)

	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	info.add_child(top)

	var name_label: Label = Label.new()
	name_label.text = str(entry.get("name", "Unknown"))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	top.add_child(name_label)

	var alive: bool = bool(entry.get("alive", false))
	var status: Label = Label.new()
	status.text = "Alive" if alive else "Fallen"
	status.add_theme_font_size_override("font_size", TacticsControls.ui_font(12))
	status.add_theme_color_override(
		"font_color",
		Color(0.55, 0.85, 0.5) if alive else Color(0.85, 0.4, 0.4)
	)
	top.add_child(status)

	var xp_gained: int = int(entry.get("xp_gained", 0))
	var level_before: int = int(entry.get("level_before", 0))
	var level_after: int = int(entry.get("level_after", level_before))
	var xp_line: Label = Label.new()
	if xp_gained > 0:
		if level_after > level_before:
			xp_line.text = "Lv %d → %d   +%d XP" % [level_before, level_after, xp_gained]
			xp_line.add_theme_color_override("font_color", Color(0.85, 0.8, 0.45))
		else:
			xp_line.text = "Lv %d   +%d XP" % [level_after, xp_gained]
			xp_line.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
	else:
		xp_line.text = "Lv %d" % level_after
		xp_line.add_theme_color_override("font_color", Color(0.55, 0.55, 0.6))
	xp_line.add_theme_font_size_override("font_size", TacticsControls.ui_font(12))
	info.add_child(xp_line)
	return row


func _make_enemy_row(entry: Dictionary) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_make_portrait(str(entry.get("sprite", ""))))

	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	row.add_child(info)

	var name_label: Label = Label.new()
	name_label.text = str(entry.get("name", "Unknown"))
	name_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	info.add_child(name_label)

	var drops: Array = entry.get("drops", [])
	if drops.is_empty():
		info.add_child(_make_muted("No drop"))
	else:
		var drops_row: HBoxContainer = HBoxContainer.new()
		drops_row.add_theme_constant_override("separation", 6)
		info.add_child(drops_row)
		for drop: Variant in drops:
			if drop is Dictionary:
				drops_row.add_child(_make_drop_chip(drop))
	return row


func _make_drop_chip(drop: Dictionary) -> HBoxContainer:
	var chip: HBoxContainer = HBoxContainer.new()
	chip.add_theme_constant_override("separation", 4)
	chip.add_child(_make_item_icon(str(drop.get("icon", ""))))
	var name_label: Label = Label.new()
	var item_name: String = str(drop.get("item_name", "Item"))
	var added: bool = bool(drop.get("added", true))
	name_label.text = item_name if added else "%s (bag full)" % item_name
	name_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(12))
	name_label.add_theme_color_override(
		"font_color",
		Color(0.85, 0.8, 0.55) if added else Color(0.85, 0.45, 0.4)
	)
	chip.add_child(name_label)
	return chip


func _make_portrait(sprite_path: String) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.custom_minimum_size = TacticsControls.ui_size(PORTRAIT_SIZE)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if sprite_path != "" and ResourceLoader.exists(sprite_path):
		var tex: Texture2D = load(sprite_path)
		if tex:
			var atlas: AtlasTexture = AtlasTexture.new()
			atlas.atlas = tex
			var cell: float = float(tex.get_height()) / 2.0
			if cell <= 0.0:
				cell = float(tex.get_width())
			atlas.region = Rect2(0, 0, cell, cell)
			rect.texture = atlas
	return rect


func _make_item_icon(icon_path: String) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.custom_minimum_size = TacticsControls.ui_size(ICON_SIZE)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if icon_path != "" and ResourceLoader.exists(icon_path):
		rect.texture = load(icon_path)
	return rect
