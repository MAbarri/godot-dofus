class_name HeroStatsPanel
extends PanelContainer

signal stats_changed(hero_id: String)

const FALLBACK_ROSTER: Array[String] = ["knight"]
const ROSTER_PATH: String = "res://data/models/world/stats/player_roster.json"
const HERO_STATS_DIR: String = "res://data/models/world/stats/hero/"
const PORTRAIT_SHEET_VFRAMES: int = 2
const PORTRAIT_SHEET_FRONT_FRAME: int = 0

const MARGIN_LANDSCAPE: float = 48.0
const MARGIN_PORTRAIT: float = 28.0
const TOP_MARGIN_LANDSCAPE: float = 56.0
const TOP_MARGIN_PORTRAIT: float = 280.0
const GAP_ABOVE_HUD: float = 20.0
const MAX_WIDTH_LANDSCAPE: float = 1720.0
const MAX_WIDTH_PORTRAIT: float = 520.0
const MAX_HEIGHT_LANDSCAPE: float = 480.0
const MAX_HEIGHT_PORTRAIT: float = 520.0
const PORTRAIT_PANEL_SCALE: float = 1.1
const SPEND_BTN_SIZE: Vector2 = Vector2(22, 22)

var _inv_service: InventoryService = null
var _progress_service: ProgressService = null
var _selected_hero_id: String = ""
var _heroes: Array[String] = []
var _is_portrait: bool = false
var _hero_tab_group: ButtonGroup = ButtonGroup.new()
var _alloc_box: VBoxContainer = null
var _derived_label: Label = null
var _xp_level_label: Label = null
var _xp_bar: ProgressBar = null
var _xp_text: Label = null
var _pending: Dictionary = ProgressService.empty_allocated()
var _confirm_btn: Button = null


func _ready() -> void:
	_apply_dark_panel()
	_reposition()
	get_tree().root.size_changed.connect(_on_viewport_resized)


func _on_viewport_resized() -> void:
	var was_portrait: bool = _is_portrait
	_reposition()
	if visible and _is_portrait != was_portrait:
		_rebuild()


func _apply_dark_panel() -> void:
	pass


func _reposition() -> void:
	clip_contents = true
	var view_size: Vector2 = Vector2(TacticsControls.layout_size())
	_is_portrait = view_size.y > view_size.x
	var bar_h: float = _hud_height(view_size)
	var top_m: float = TOP_MARGIN_PORTRAIT if _is_portrait else TOP_MARGIN_LANDSCAPE
	var side_m: float = MARGIN_PORTRAIT if _is_portrait else MARGIN_LANDSCAPE
	var avail_h: float = maxf(1.0, view_size.y - bar_h - GAP_ABOVE_HUD - top_m)
	var max_h: float = MAX_HEIGHT_PORTRAIT if _is_portrait else MAX_HEIGHT_LANDSCAPE * TacticsControls.ui_scale()
	var max_w: float = MAX_WIDTH_PORTRAIT if _is_portrait else MAX_WIDTH_LANDSCAPE
	var card_w: float = minf(max_w, view_size.x - side_m * 2.0)
	var card_h: float = minf(avail_h, max_h)
	if _is_portrait:
		card_w = minf(card_w * PORTRAIT_PANEL_SCALE, view_size.x - side_m * 2.0)
		card_h = minf(card_h * PORTRAIT_PANEL_SCALE, avail_h)
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	anchor_bottom = 0.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_END
	offset_left = -card_w * 0.5
	offset_right = card_w * 0.5
	offset_top = top_m
	offset_bottom = top_m + card_h


func _hud_height(view_size: Vector2) -> float:
	return TacticsControls.hud_clearance(view_size.y)


func open(inv_service: InventoryService, default_hero_id: String = "") -> void:
	_inv_service = inv_service
	_progress_service = null
	var main: Node = get_tree().root.get_child(0) if get_tree() else null
	if main and main.get("progress_service") is ProgressService:
		_progress_service = main.progress_service
	_heroes = _load_roster()
	if default_hero_id != "" and _heroes.has(default_hero_id):
		_selected_hero_id = default_hero_id
	elif not _heroes.has(_selected_hero_id):
		_selected_hero_id = _heroes[0] if not _heroes.is_empty() else ""
	_clear_pending()
	_reposition()
	_rebuild()
	visible = true


func close() -> void:
	_clear_pending()
	visible = false


func _load_roster() -> Array[String]:
	var ids: Array[String] = []
	if FileAccess.file_exists(ROSTER_PATH):
		var file: FileAccess = FileAccess.open(ROSTER_PATH, FileAccess.READ)
		if file:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			file.close()
			if parsed is Dictionary and parsed.has("heroes") and parsed["heroes"] is Array:
				for id: Variant in parsed["heroes"]:
					if id is String:
						ids.append(id)
	if ids.is_empty():
		ids = FALLBACK_ROSTER.duplicate()
	return ids


func _compute_preview_stats(hero_id: String) -> Stats:
	var preview: Stats = Stats.new()
	preview.expertise = hero_id
	var base_path: String = HERO_STATS_DIR + hero_id + ".tres"
	if ResourceLoader.exists(base_path):
		var base_stats: StatsResource = load(base_path) as StatsResource
		if base_stats:
			preview.import_stats(base_stats)
	if _inv_service:
		preview.apply_equipment(_inv_service)
	if _progress_service:
		preview.apply_progress(_progress_service)
	for key: String in ProgressService.STAT_KEYS:
		preview.set(key, int(preview.get(key)) + int(_pending.get(key, 0)))
	preview._recalculate_derived()
	return preview


func _rebuild() -> void:
	_confirm_btn = null
	for child: Node in get_children():
		child.queue_free()
	var pad: MarginContainer = MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_top", 24 if _is_portrait else 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(pad)
	var outer: VBoxContainer = VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 8)
	pad.add_child(outer)
	_build_header(outer)
	_build_hero_tabs(outer)
	_build_body(outer)


func _build_header(outer: VBoxContainer) -> void:
	var header: HBoxContainer = HBoxContainer.new()
	outer.add_child(header)
	var title: Label = Label.new()
	title.text = "Stats"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", _font(18))
	header.add_child(title)
	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(32, 32))
	close_btn.add_theme_font_size_override("font_size", _font(16))
	close_btn.pressed.connect(close)
	header.add_child(close_btn)


func _build_hero_tabs(outer: VBoxContainer) -> void:
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	outer.add_child(tabs)
	for hero_id: String in _heroes:
		var tab: Button = Button.new()
		var display: String = hero_id.capitalize()
		var sprite_path: String = "res://assets/textures/actor/character/chr_pawn_%s.png" % hero_id
		var stats_path: String = HERO_STATS_DIR + hero_id + ".tres"
		if ResourceLoader.exists(stats_path):
			var stats_res: StatsResource = load(stats_path) as StatsResource
			if stats_res:
				display = stats_res.get_display_name()
				if stats_res.sprite != "":
					sprite_path = stats_res.sprite
		tab.text = display
		tab.toggle_mode = true
		tab.button_pressed = (hero_id == _selected_hero_id)
		tab.button_group = _hero_tab_group
		tab.custom_minimum_size = TacticsControls.ui_size(Vector2(88, 28))
		tab.add_theme_font_size_override("font_size", _font(13))
		if ResourceLoader.exists(sprite_path):
			tab.icon = _make_portrait_texture(sprite_path)
			tab.expand_icon = false
		tab.pressed.connect(_on_hero_tab_pressed.bind(hero_id))
		tabs.add_child(tab)


func _on_hero_tab_pressed(hero_id: String) -> void:
	_clear_pending()
	_selected_hero_id = hero_id
	_rebuild()


func _build_body(outer: VBoxContainer) -> void:
	var body: VBoxContainer = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	outer.add_child(body)

	_xp_level_label = Label.new()
	_xp_level_label.add_theme_font_size_override("font_size", _font(13))
	_xp_level_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	body.add_child(_xp_level_label)

	var xp_row: HBoxContainer = HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	body.add_child(xp_row)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = TacticsControls.ui_size(Vector2(80, 12))
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.show_percentage = false
	_xp_bar.add_theme_stylebox_override("fill", _make_flat_style(Color(0.85, 0.68, 0.22, 1)))
	_xp_bar.add_theme_stylebox_override("background", _make_flat_style(Color(0.07, 0.08, 0.12, 1)))
	_xp_bar.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	xp_row.add_child(_xp_bar)
	_xp_text = Label.new()
	_xp_text.add_theme_font_size_override("font_size", _font(11))
	_xp_text.add_theme_color_override("font_color", Color(0.88, 0.88, 0.88, 1))
	xp_row.add_child(_xp_text)

	_alloc_box = VBoxContainer.new()
	_alloc_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_alloc_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_alloc_box.add_theme_constant_override("separation", 2)

	var derived_wrap: VBoxContainer = VBoxContainer.new()
	derived_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	derived_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	derived_wrap.add_theme_constant_override("separation", 4)

	var derived_title: Label = Label.new()
	derived_title.text = "Derived"
	derived_title.add_theme_font_size_override("font_size", _font(13))
	derived_title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	derived_wrap.add_child(derived_title)

	_derived_label = Label.new()
	_derived_label.add_theme_font_size_override("font_size", _font(12))
	_derived_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	derived_wrap.add_child(_derived_label)

	if _is_portrait:
		var alloc_title: Label = Label.new()
		alloc_title.text = "Attributes"
		alloc_title.add_theme_font_size_override("font_size", _font(13))
		alloc_title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
		body.add_child(alloc_title)
		body.add_child(_alloc_box)
		body.add_child(derived_wrap)
	else:
		var cols: HBoxContainer = HBoxContainer.new()
		cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cols.add_theme_constant_override("separation", 24)
		body.add_child(cols)
		var alloc_col: VBoxContainer = VBoxContainer.new()
		alloc_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		alloc_col.size_flags_stretch_ratio = 1.0
		alloc_col.add_theme_constant_override("separation", 4)
		var alloc_title: Label = Label.new()
		alloc_title.text = "Attributes"
		alloc_title.add_theme_font_size_override("font_size", _font(13))
		alloc_title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
		alloc_col.add_child(alloc_title)
		alloc_col.add_child(_alloc_box)
		cols.add_child(alloc_col)
		derived_wrap.size_flags_stretch_ratio = 1.0
		cols.add_child(derived_wrap)

	_confirm_btn = Button.new()
	_confirm_btn.text = "Confirm"
	_confirm_btn.visible = false
	_confirm_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(140, 36))
	_confirm_btn.add_theme_font_size_override("font_size", _font(16))
	_confirm_btn.pressed.connect(_confirm_pending)
	var confirm_row: HBoxContainer = HBoxContainer.new()
	confirm_row.alignment = BoxContainer.ALIGNMENT_CENTER
	confirm_row.add_child(_confirm_btn)
	body.add_child(confirm_row)

	_refresh_stats()


func _refresh_stats() -> void:
	var preview: Stats = _compute_preview_stats(_selected_hero_id)
	if _alloc_box:
		for child: Node in _alloc_box.get_children():
			child.queue_free()
		var unspent: int = _remaining_unspent()
		var unspent_lbl: Label = Label.new()
		unspent_lbl.add_theme_font_size_override("font_size", _font(12))
		unspent_lbl.add_theme_color_override("font_color", Color(0.85, 0.78, 0.4))
		unspent_lbl.text = "Unspent points: %d" % unspent
		_alloc_box.add_child(unspent_lbl)
		var rows: Array[Array] = [
			["Vitality", "vitality", preview.vitality],
			["Strength", "strength", preview.strength],
			["Agility", "agility", preview.agility],
			["Intelligence", "intelligence", preview.intelligence],
			["Wisdom", "wisdom", preview.wisdom],
		]
		for row: Array in rows:
			var h: HBoxContainer = HBoxContainer.new()
			h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_theme_constant_override("separation", 8)
			var lbl: Label = Label.new()
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lbl.add_theme_font_size_override("font_size", _font(13))
			var extra: int = int(_pending.get(str(row[1]), 0))
			if extra > 0:
				lbl.text = "%s  %d  (+%d)" % [str(row[0]), int(row[2]), extra]
			else:
				lbl.text = "%s  %d" % [str(row[0]), int(row[2])]
			h.add_child(lbl)
			var btn: Button = Button.new()
			var cost: int = _next_point_cost(str(row[1]))
			btn.text = "+2" if cost > 1 else "+"
			btn.disabled = unspent < cost
			btn.custom_minimum_size = TacticsControls.ui_size(SPEND_BTN_SIZE)
			btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			btn.add_theme_font_size_override("font_size", _font(14))
			var compact: StyleBoxFlat = _make_flat_style(Color(0.22, 0.24, 0.30, 1))
			compact.content_margin_left = 0
			compact.content_margin_right = 0
			compact.content_margin_top = 0
			compact.content_margin_bottom = 0
			btn.add_theme_stylebox_override("normal", compact)
			btn.add_theme_stylebox_override("hover", _make_flat_style(Color(0.30, 0.32, 0.38, 1)))
			btn.add_theme_stylebox_override("pressed", _make_flat_style(Color(0.18, 0.20, 0.26, 1)))
			btn.add_theme_stylebox_override("disabled", _make_flat_style(Color(0.16, 0.16, 0.18, 1)))
			btn.pressed.connect(_on_spend_stat.bind(str(row[1])))
			h.add_child(btn)
			_alloc_box.add_child(h)
	var lines: Array[String] = [
		"HP:        %d" % preview.max_health,
		"Crit:      %.0f%% / +%.0f%%" % [preview.crit_rate, preview.crit_damage],
		"Power:     %d" % preview.power,
		"Res Phys:  %.0f%%" % CombatFormula.resist_percent(preview, SpellResource.DamageType.PHYSICAL),
		"Res Earth: %.0f%%" % CombatFormula.resist_percent(preview, SpellResource.DamageType.EARTH),
		"Res Water: %.0f%%" % CombatFormula.resist_percent(preview, SpellResource.DamageType.WATER),
		"Res Fire:  %.0f%%" % CombatFormula.resist_percent(preview, SpellResource.DamageType.FIRE),
		"Res Air:   %.0f%%" % CombatFormula.resist_percent(preview, SpellResource.DamageType.AIR),
		"Movement:  %d" % preview.movement,
		"Range:     %d" % preview.cast_range,
		"MP:        %d" % preview.mp_max,
		"AP:        %d" % preview.ap_max,
		"Spells:    %d" % preview.spells.size(),
	]
	_derived_label.text = "\n".join(lines)
	preview.free()
	if _confirm_btn:
		_confirm_btn.visible = _pending_total() > 0
	_refresh_xp_bar()


func _on_spend_stat(stat_key: String) -> void:
	if _progress_service == null:
		return
	if _remaining_unspent() < _next_point_cost(stat_key):
		return
	_pending[stat_key] = int(_pending.get(stat_key, 0)) + 1
	_refresh_stats()


func _confirm_pending() -> void:
	if _progress_service == null or _pending_total() <= 0:
		return
	if _progress_service.apply_stat_spends(_selected_hero_id, _pending):
		stats_changed.emit(_selected_hero_id)
	_clear_pending()
	_refresh_stats()


func _clear_pending() -> void:
	_pending = ProgressService.empty_allocated()


func _pending_total() -> int:
	var n: int = 0
	for key: String in ProgressService.STAT_KEYS:
		n += int(_pending.get(key, 0))
	return n


func _pending_spent() -> int:
	if _progress_service == null:
		return 0
	var spent: int = 0
	var allocated: Dictionary = _progress_service.get_allocated(_selected_hero_id)
	for key: String in ProgressService.STAT_KEYS:
		var extra: int = int(_pending.get(key, 0))
		if extra <= 0:
			continue
		var kit: int = ProgressService.kit_stat(_selected_hero_id, key)
		var saved: int = int(allocated.get(key, 0))
		spent += ProgressService.spent_points_for_stat(kit, saved + extra) \
			- ProgressService.spent_points_for_stat(kit, saved)
	return spent


func _remaining_unspent() -> int:
	if _progress_service == null:
		return 0
	return maxi(0, _progress_service.get_unspent_points(_selected_hero_id) - _pending_spent())


func _next_point_cost(stat_key: String) -> int:
	if _progress_service == null:
		return 1
	var kit: int = ProgressService.kit_stat(_selected_hero_id, stat_key)
	var saved: int = int(_progress_service.get_allocated(_selected_hero_id).get(stat_key, 0))
	var extra: int = int(_pending.get(stat_key, 0))
	return ProgressService.stat_point_cost(kit + saved + extra)


func _font(size_px: int) -> int:
	if _is_portrait:
		return TacticsControls.ui_font(size_px)
	var bump: int = 4 if TacticsControls.is_handheld() else 2
	return TacticsControls.ui_font(size_px + bump)


func _refresh_xp_bar() -> void:
	var level: int = 0
	var xp: int = 0
	if _progress_service:
		level = _progress_service.get_level(_selected_hero_id)
		xp = _progress_service.get_xp(_selected_hero_id)
	var needed: int = ProgressService.xp_to_next(level)
	_xp_level_label.text = "Level %d" % level
	if needed <= 0:
		_xp_bar.max_value = 1
		_xp_bar.value = 1
		_xp_text.text = "MAX"
	else:
		_xp_bar.max_value = needed
		_xp_bar.value = xp
		_xp_text.text = "%d / %d XP" % [xp, needed]


func _make_flat_style(color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(3)
	style.content_margin_left = 0
	style.content_margin_right = 0
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	return style


func _make_portrait_texture(sprite_path: String) -> Texture2D:
	var full: Texture2D = load(sprite_path)
	if not full:
		return null
	var cell_w: float = float(full.get_height() / PORTRAIT_SHEET_VFRAMES)
	var frame_h: float = float(full.get_height()) / float(PORTRAIT_SHEET_VFRAMES)
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = full
	atlas.region = Rect2(0, PORTRAIT_SHEET_FRONT_FRAME * frame_h, cell_w, frame_h)
	return atlas
