class_name HeroSpellsPanel
extends PanelContainer

signal hero_selected(hero_id: String)
signal hotbar_changed(hero_id: String)
signal closed

const FALLBACK_ROSTER: Array[String] = ["archer", "chemist", "cleric", "knight"]
const ROSTER_PATH: String = "res://data/models/world/stats/player_roster.json"
const HERO_STATS_DIR: String = "res://data/models/world/stats/hero/"
const PORTRAIT_SHEET_VFRAMES: int = 2
const PORTRAIT_SHEET_FRONT_FRAME: int = 0

const MARGIN_LANDSCAPE: float = 72.0
const MARGIN_PORTRAIT: float = 28.0
const TOP_MARGIN_LANDSCAPE: float = 20.0
const TOP_MARGIN_PORTRAIT: float = 16.0
const GAP_ABOVE_HUD: float = 20.0
const MAX_WIDTH: float = 640.0
const MAX_HEIGHT_LANDSCAPE: float = 480.0
const MAX_HEIGHT_PORTRAIT: float = 520.0
const TABLE_COLUMNS: int = 7

var _inv_service: InventoryService = null
var _hotbar_service: HotbarService = null
var _selected_hero_id: String = ""
var _heroes: Array[String] = []
var _is_portrait: bool = false
var _show_extra: bool = false
var _hero_tab_group: ButtonGroup = ButtonGroup.new()
var _kind_tab_group: ButtonGroup = ButtonGroup.new()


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
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0.14, 0.15, 0.20, 0.82)
	box.set_corner_radius_all(8)
	box.set_border_width_all(1)
	box.border_color = Color(0.18, 0.16, 0.12, 0.9)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	add_theme_stylebox_override("panel", box)


func _reposition() -> void:
	clip_contents = true
	var view_size: Vector2 = get_viewport_rect().size
	_is_portrait = view_size.y > view_size.x
	var bar_h: float = _hud_height(view_size)
	var top_m: float = TOP_MARGIN_PORTRAIT if _is_portrait else TOP_MARGIN_LANDSCAPE
	var side_m: float = MARGIN_PORTRAIT if _is_portrait else MARGIN_LANDSCAPE
	var avail_h: float = maxf(1.0, view_size.y - bar_h - GAP_ABOVE_HUD - top_m)
	var max_h: float = MAX_HEIGHT_PORTRAIT if _is_portrait else MAX_HEIGHT_LANDSCAPE
	var card_w: float = minf(MAX_WIDTH, view_size.x - side_m * 2.0)
	var card_h: float = minf(avail_h, max_h)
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
	var hud: Node = get_parent().get_node_or_null("%HUDBar") if get_parent() else null
	if hud is Control and (hud as Control).size.y > 1.0:
		return (hud as Control).size.y
	if _is_portrait:
		return floor(view_size.y * TacticsControls.HUD_HEIGHT_PORTRAIT_RATIO)
	return TacticsControls.HUD_HEIGHT_LANDSCAPE


func open(inv_service: InventoryService, hotbar_service: HotbarService, default_hero_id: String = "") -> void:
	_inv_service = inv_service
	_hotbar_service = hotbar_service
	_heroes = _load_roster()
	if default_hero_id != "" and _heroes.has(default_hero_id):
		_selected_hero_id = default_hero_id
	elif not _heroes.has(_selected_hero_id):
		_selected_hero_id = _heroes[0] if not _heroes.is_empty() else ""
	_prepare_hotbar()
	_reposition()
	_rebuild()
	visible = true


func close() -> void:
	var was_visible: bool = visible
	visible = false
	if was_visible:
		closed.emit()


func refresh() -> void:
	if visible:
		_prepare_hotbar()
		_rebuild()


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


func _rebuild() -> void:
	for child: Node in get_children():
		child.queue_free()
	var pad: MarginContainer = MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_top", 6)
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
	_build_kind_tabs(outer)
	_build_table(outer)


func _build_header(outer: VBoxContainer) -> void:
	var header: HBoxContainer = HBoxContainer.new()
	outer.add_child(header)
	var title: Label = Label.new()
	title.text = "Spells"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	header.add_child(title)
	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(32, 32)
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
		tab.custom_minimum_size = Vector2(88, 28)
		if ResourceLoader.exists(sprite_path):
			tab.icon = _make_portrait_texture(sprite_path)
			tab.expand_icon = false
		tab.pressed.connect(_on_hero_tab_pressed.bind(hero_id))
		tabs.add_child(tab)


func _on_hero_tab_pressed(hero_id: String) -> void:
	_selected_hero_id = hero_id
	_prepare_hotbar()
	hero_selected.emit(hero_id)
	_rebuild()


func _build_kind_tabs(outer: VBoxContainer) -> void:
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	outer.add_child(tabs)
	var class_tab: Button = Button.new()
	class_tab.text = "Character"
	class_tab.toggle_mode = true
	class_tab.button_pressed = not _show_extra
	class_tab.button_group = _kind_tab_group
	class_tab.custom_minimum_size = Vector2(110, 28)
	class_tab.pressed.connect(_on_kind_tab_pressed.bind(false))
	tabs.add_child(class_tab)
	var extra_tab: Button = Button.new()
	extra_tab.text = "Extra"
	extra_tab.toggle_mode = true
	extra_tab.button_pressed = _show_extra
	extra_tab.button_group = _kind_tab_group
	extra_tab.custom_minimum_size = Vector2(110, 28)
	extra_tab.pressed.connect(_on_kind_tab_pressed.bind(true))
	tabs.add_child(extra_tab)


func _on_kind_tab_pressed(show_extra: bool) -> void:
	_show_extra = show_extra
	_rebuild()


func _build_table(outer: VBoxContainer) -> void:
	var extras: Array[Dictionary] = []
	var class_spells: Array[SpellResource] = []
	if _show_extra:
		extras = _extra_spells()
	else:
		class_spells = _class_spells()
	if _show_extra and extras.is_empty():
		outer.add_child(_make_empty("No extra spells from equipment."))
		return
	if not _show_extra and class_spells.is_empty():
		outer.add_child(_make_empty("No class spells."))
		return
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var grid: GridContainer = GridContainer.new()
	grid.columns = TABLE_COLUMNS
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	var headers: Array[String] = ["Spell", "Type", "Element", "AP", "Range", "Power", "Casts"]
	for header: String in headers:
		grid.add_child(_make_cell(header, true))
	if _show_extra:
		for entry: Dictionary in extras:
			var spell: SpellResource = entry.get("spell") as SpellResource
			if spell:
				_add_spell_row(grid, spell, str(entry.get("source", "")))
	else:
		for spell: SpellResource in class_spells:
			_add_spell_row(grid, spell, "")


func _class_spells() -> Array[SpellResource]:
	var out: Array[SpellResource] = []
	var path: String = HERO_STATS_DIR + _selected_hero_id + ".tres"
	if not ResourceLoader.exists(path):
		return out
	var base_stats: StatsResource = load(path) as StatsResource
	if base_stats == null:
		return out
	for spell: SpellResource in base_stats.spells:
		if spell:
			out.append(spell)
	return out


func _extra_spells() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _inv_service == null or not _inv_service.inventory.equipment.has(_selected_hero_id):
		return out
	var equipped: Dictionary = _inv_service.inventory.equipment[_selected_hero_id]
	for slot: Variant in equipped.keys():
		var item: ItemResource = equipped[slot] as ItemResource
		if item and item.granted_spell:
			out.append({"spell": item.granted_spell, "source": item.item_name})
	return out


func _prepare_hotbar() -> void:
	if _hotbar_service == null or _selected_hero_id == "":
		return
	var spells: Array = _class_spells()
	for entry: Dictionary in _extra_spells():
		var spell: SpellResource = entry.get("spell") as SpellResource
		if spell and not spells.has(spell):
			spells.append(spell)
	var consumables: Array[ItemResource] = _inv_service.get_available_consumables() if _inv_service else []
	_hotbar_service.ensure_default(_selected_hero_id, spells, consumables)


func _add_spell_row(grid: GridContainer, spell: SpellResource, source: String) -> void:
	var assigned_slot: int = _hotbar_service.find_slot(
		_selected_hero_id, "spell", spell.resource_path) if _hotbar_service else -1
	var spell_btn: Button = Button.new()
	spell_btn.custom_minimum_size = Vector2(160, 36)
	spell_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spell_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	spell_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if spell.icon != "" and ResourceLoader.exists(spell.icon):
		spell_btn.icon = load(spell.icon)
	spell_btn.text = spell.spell_name
	if source != "":
		spell_btn.text += " / " + source
	if assigned_slot >= 0:
		spell_btn.text += "  [Slot %d]" % (assigned_slot + 1)
	spell_btn.tooltip_text = "Remove from slot %d" % (assigned_slot + 1) if assigned_slot >= 0 else "Assign to next empty slot"
	spell_btn.pressed.connect(_on_spell_pressed.bind(spell))
	grid.add_child(spell_btn)
	grid.add_child(_make_cell(_effect_name(spell), false))
	grid.add_child(_make_cell(_element_name(spell), false))
	grid.add_child(_make_cell(str(spell.ap_cost), false))
	grid.add_child(_make_cell(_range_text(spell), false))
	grid.add_child(_make_cell(_power_text(spell), false))
	grid.add_child(_make_cell(str(spell.max_casts_per_turn), false))


func _on_spell_pressed(spell: SpellResource) -> void:
	if _hotbar_service == null:
		return
	if _hotbar_service.toggle_entry(_selected_hero_id, "spell", spell.resource_path):
		hotbar_changed.emit(_selected_hero_id)
		_rebuild()


func _make_empty(text_value: String) -> Label:
	var empty: Label = Label.new()
	empty.text = text_value
	empty.add_theme_font_size_override("font_size", 13)
	empty.add_theme_color_override("font_color", Color(0.7, 0.7, 0.72))
	empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return empty


func _make_cell(text_value: String, header: bool) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", 12 if header else 13)
	if header:
		lbl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	return lbl


func _effect_name(spell: SpellResource) -> String:
	var names: PackedStringArray = PackedStringArray()
	for effect: SpellEffect in spell.get_effects():
		var label: String = _kind_name(effect.kind)
		if not names.has(label):
			names.append(label)
	return " + ".join(names) if not names.is_empty() else "—"


func _kind_name(kind: SpellEffect.Kind) -> String:
	match kind:
		SpellEffect.Kind.HEAL:
			return "Heal"
		SpellEffect.Kind.SHIELD:
			return "Shield"
		SpellEffect.Kind.PUSH:
			return "Push"
		SpellEffect.Kind.PULL:
			return "Pull"
		SpellEffect.Kind.SWAP:
			return "Swap"
		SpellEffect.Kind.AP:
			return "AP"
		SpellEffect.Kind.MP:
			return "MP"
		SpellEffect.Kind.RANGE_BUFF:
			return "Range+"
		SpellEffect.Kind.RANGE_DEBUFF:
			return "Range-"
		SpellEffect.Kind.POWER_BUFF:
			return "Power+"
		SpellEffect.Kind.POWER_DEBUFF:
			return "Power-"
		SpellEffect.Kind.CRIT_RATE_BUFF:
			return "CritRate+"
		SpellEffect.Kind.CRIT_RATE_DEBUFF:
			return "CritRate-"
		SpellEffect.Kind.CRIT_DAMAGE_BUFF:
			return "CritDmg+"
		SpellEffect.Kind.CRIT_DAMAGE_DEBUFF:
			return "CritDmg-"
		SpellEffect.Kind.POISON:
			return "Poison"
		SpellEffect.Kind.STUN:
			return "Stun"
		SpellEffect.Kind.REFLECT:
			return "Reflect"
		_:
			return "Damage"


func _element_name(spell: SpellResource) -> String:
	for effect: SpellEffect in spell.get_effects():
		if effect.kind == SpellEffect.Kind.DAMAGE or effect.kind == SpellEffect.Kind.POISON:
			match effect.damage_type:
				SpellResource.DamageType.EARTH:
					return "Earth"
				SpellResource.DamageType.FIRE:
					return "Fire"
				SpellResource.DamageType.WATER:
					return "Water"
				SpellResource.DamageType.AIR:
					return "Air"
				_:
					return "Physical"
	return "—"


func _range_text(spell: SpellResource) -> String:
	var text: String = str(spell.max_range) if spell.min_range == spell.max_range else "%d–%d" % [spell.min_range, spell.max_range]
	if spell.uses_caster_range:
		text += " + range"
	var shape: String = _shape_name(spell)
	if shape != "":
		text += " · " + shape
	return text


func _shape_name(spell: SpellResource) -> String:
	match spell.shape:
		SpellShape.Type.BOX:
			return "Box %d" % spell.shape_size
		SpellShape.Type.LINE:
			return "Line %d" % spell.shape_size
		SpellShape.Type.CROSS:
			return "Cross %d" % spell.shape_size
		SpellShape.Type.CIRCLE:
			return "Circle %d" % spell.shape_size
		SpellShape.Type.CONE:
			return "Cone %d" % spell.shape_size
		SpellShape.Type.RING:
			return "Ring %d" % spell.shape_size
		SpellShape.Type.CUSTOM:
			return "Custom"
		_:
			return ""


func _power_text(spell: SpellResource) -> String:
	return str(spell.primary_power())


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
