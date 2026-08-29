class_name DialoguePanel
extends PanelContainer

signal dialogue_finished(reward_item_path: String, action: String)

const MARGIN_LANDSCAPE: float = 48.0
const MARGIN_PORTRAIT: float = 16.0
const GAP_ABOVE_HUD: float = 12.0
const MAX_WIDTH_LANDSCAPE: float = 780.0
const MAX_HEIGHT_LANDSCAPE: float = 340.0
const MAX_HEIGHT_PORTRAIT: float = 460.0
const HERO_STATS_DIR: String = "res://data/models/world/stats/hero/"
const PORTRAIT_SHEET_VFRAMES: int = 2

var _pages: Array[String] = []
var _page_speakers: Array[String] = []
var _page_index: int = 0
var _speaker: String = ""
var _info: String = ""
var _reward_item_path: String = ""
var _npc_sprite_path: String = ""
var _hero_sprites: Dictionary = {}
var _title_label: Label = null
var _info_label: Label = null
var _body_label: Label = null
var _continue_btn: Button = null
var _service_row: HBoxContainer = null
var _npc_data: Dictionary = {}
var _portrait: TextureRect = null
var _built: bool = false


func _ready() -> void:
	_load_hero_sprites()
	_apply_dark_panel()
	_reposition()
	get_tree().root.size_changed.connect(_reposition)


func _apply_dark_panel() -> void:
	pass


func _reposition() -> void:
	var win_size: Vector2i = TacticsControls.layout_size()
	var is_portrait: bool = win_size.y > win_size.x
	var bar_h: float = TacticsControls.hud_clearance(float(win_size.y))
	var avail_h: float = maxf(1.0, float(win_size.y) - bar_h - GAP_ABOVE_HUD)
	var margin: float = MARGIN_PORTRAIT if is_portrait else MARGIN_LANDSCAPE
	var card_w: float = minf(MAX_WIDTH_LANDSCAPE, float(win_size.x) - margin * 2.0)
	var max_h: float = MAX_HEIGHT_PORTRAIT if is_portrait else MAX_HEIGHT_LANDSCAPE * TacticsControls.ui_scale()
	var card_h: float = minf(avail_h - 16.0, max_h)
	var center_y: float = (avail_h * 0.5) / float(win_size.y)
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = center_y
	anchor_bottom = center_y
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	offset_left = -card_w * 0.5
	offset_right = card_w * 0.5
	offset_top = -card_h * 0.5
	offset_bottom = card_h * 0.5
	_apply_ui_scale()


func open(data: Dictionary) -> void:
	_npc_data = data
	_speaker = str(data.get("name", "NPC"))
	_info = str(data.get("info", "")).strip_edges()
	_reward_item_path = str(data.get("reward_item", ""))
	_npc_sprite_path = str(data.get("sprite", ""))
	_pages.clear()
	_page_speakers.clear()
	var raw: Variant = data.get("dialogue", [])
	if raw is Array:
		for line: Variant in raw:
			var parsed: PackedStringArray = _parse_dialogue_line(str(line), _speaker)
			_page_speakers.append(parsed[0])
			_pages.append(parsed[1])
	if _pages.is_empty():
		_pages.append("...")
		_page_speakers.append(_speaker)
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
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(margin)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(row)

	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = 1.0
	row.add_child(col)

	var title: Label = Label.new()
	title.add_theme_font_size_override("font_size", TacticsControls.ui_font(22))
	title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	col.add_child(title)
	_title_label = title

	var info: Label = Label.new()
	info.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	info.add_theme_color_override("font_color", Color(0.72, 0.7, 0.62))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(info)
	_info_label = info

	_body_label = Label.new()
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	col.add_child(_body_label)

	_continue_btn = Button.new()
	_continue_btn.text = "Continue"
	_continue_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(160, 44))
	_continue_btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	_continue_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_continue_btn.pressed.connect(_on_continue_pressed)
	col.add_child(_continue_btn)

	_service_row = HBoxContainer.new()
	_service_row.add_theme_constant_override("separation", 8)
	_service_row.visible = false
	col.add_child(_service_row)

	_portrait = TextureRect.new()
	_portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portrait.size_flags_stretch_ratio = 1.0
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_portrait)
	_apply_ui_scale()


func _apply_ui_scale() -> void:
	if _title_label:
		_title_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(22))
	if _info_label:
		_info_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	if _body_label:
		_body_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	if _continue_btn:
		_continue_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(160, 44))
		_continue_btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))


func _parse_dialogue_line(line: String, default_speaker: String) -> PackedStringArray:
	var sep: String = " :: "
	var idx: int = line.find(sep)
	if idx > 0:
		var speaker: String = line.substr(0, idx).strip_edges()
		var body: String = line.substr(idx + sep.length()).strip_edges()
		if speaker.is_empty():
			speaker = default_speaker
		return PackedStringArray([speaker, body])
	return PackedStringArray([default_speaker, line])


func _refresh() -> void:
	var speaker: String = _speaker
	if _page_index >= 0 and _page_index < _page_speakers.size():
		speaker = _page_speakers[_page_index]
	if _title_label:
		_title_label.text = speaker
	if _info_label:
		_info_label.text = _info
		_info_label.visible = not _info.is_empty()
	if _body_label:
		_body_label.text = _pages[_page_index]
	if _continue_btn:
		_continue_btn.text = "Continue"
		var last: bool = _page_index >= _pages.size() - 1
		var services: Array = _npc_services()
		_continue_btn.visible = not (last and not services.is_empty())
	if _service_row:
		_refresh_service_row()
	if _portrait:
		_portrait.texture = _portrait_for_speaker(speaker)


func _portrait_for_speaker(speaker: String) -> Texture2D:
	var path: String = _npc_sprite_path
	var key: String = speaker.to_lower()
	var npc_key: String = _speaker.to_lower()
	var matched_hero: bool = false
	for hero_key: String in _hero_sprites.keys():
		if hero_key.length() < 3:
			continue
		if key.contains(hero_key) or hero_key.contains(key):
			path = str(_hero_sprites[hero_key])
			matched_hero = true
			break
	if not matched_hero and npc_key != "" and (key.contains(npc_key) or npc_key.contains(key) or key == npc_key):
		path = _npc_sprite_path
	return _make_portrait_texture(path)


func _make_portrait_texture(sprite_path: String) -> Texture2D:
	if sprite_path == "" or not ResourceLoader.exists(sprite_path):
		return null
	var full: Texture2D = load(sprite_path)
	if full == null:
		return null
	var cell: float = float(full.get_height()) / float(PORTRAIT_SHEET_VFRAMES)
	if cell <= 0.0:
		return full
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = full
	atlas.region = Rect2(0.0, 0.0, cell, cell)
	return atlas


func _load_hero_sprites() -> void:
	_hero_sprites.clear()
	var dir: DirAccess = DirAccess.open(HERO_STATS_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".tres"):
			var stats: StatsResource = load(HERO_STATS_DIR + file_name) as StatsResource
			if stats and stats.sprite != "":
				var display: String = stats.get_display_name().strip_edges().to_lower()
				if display != "":
					_hero_sprites[display] = stats.sprite
				var expertise: String = stats.expertise.strip_edges().to_lower()
				if expertise != "":
					_hero_sprites[expertise] = stats.sprite
		file_name = dir.get_next()
	dir.list_dir_end()


func _npc_services() -> Array:
	var raw: Variant = _npc_data.get("services", [])
	if raw is Array:
		return raw
	return []


func _refresh_service_row() -> void:
	if _service_row == null:
		return
	for child: Node in _service_row.get_children():
		child.queue_free()
	var last: bool = _page_index >= _pages.size() - 1
	var services: Array = _npc_services()
	_service_row.visible = last and not services.is_empty()
	if not _service_row.visible:
		return
	if "craft" in services:
		_service_row.add_child(_make_service_btn("Craft", "craft"))
	if "trade" in services:
		_service_row.add_child(_make_service_btn("Trade", "trade"))
	_service_row.add_child(_make_service_btn("Leave", ""))


func _make_service_btn(label: String, action: String) -> Button:
	var btn: Button = Button.new()
	btn.text = label
	btn.custom_minimum_size = TacticsControls.ui_size(Vector2(120, 44))
	btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	btn.pressed.connect(_finish.bind(action))
	return btn


func _finish(action: String) -> void:
	var reward: String = _reward_item_path
	close()
	dialogue_finished.emit(reward, action)


func _on_continue_pressed() -> void:
	_page_index += 1
	if _page_index >= _pages.size():
		_finish("")
		return
	_refresh()
