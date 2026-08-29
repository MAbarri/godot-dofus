class_name InventoryPanel
extends PanelContainer
## Full-screen popup showing a hero's equipment silhouette + the shared party bag.
##
## Opened/closed by the "Inventory" button in the Actions section of the HUDBar.
## Lets the player pick which party hero to inspect (portrait tabs), see their 7
## equip slots laid out in a humanoid silhouette, and browse a 30-slot bag grid.
## Clicking an item in the bag grid opens a detail overlay (icon, description,
## effects). Equipment also offers Equip/Replace; consumables only have Close.
## Clicking a filled equip slot unequips it back into the bag.
##
## The panel is parented directly under [TacticsControls] (fullscreen overlay anchor).
## It is intentionally built programmatically to keep the .tscn clean.

## Emitted when the panel requests the player to use a consumable item (combat only).
## [param item]     The [ItemResource] to use.
signal item_use_requested(item: ItemResource)
signal hero_selected(hero_id: String)
signal hotbar_changed(hero_id: String)

## Emitted after any equip/unequip change so [TacticsControls] can push the
## change onto a live, already-spawned pawn (stat recompute + hotbar refresh).
## [param hero_id] The hero whose equipment changed (lowercase, e.g. "knight").
signal equipment_changed(hero_id: String)

## Fallback hero roster if [code]player_roster.json[/code] can't be read.
const FALLBACK_ROSTER: Array[String] = ["knight"]
const ROSTER_PATH: String = "res://data/models/world/stats/player_roster.json"
const HERO_STATS_DIR: String = "res://data/models/world/stats/hero/"

const SLOT_SIZE: Vector2 = Vector2(52, 52)
const CELL_SIZE: Vector2 = Vector2(52, 52)
## Bag grid column count — landscape gets a wide 6×5 grid, portrait a taller
## 5×6 grid (same 30-cell total), mirroring the spell hotbar's landscape/portrait
## column swap so the grid fills the available shape well in both orientations.
const BAG_COLUMNS_LANDSCAPE: int = 6
const BAG_COLUMNS_PORTRAIT: int  = 5
const BAG_TOTAL_CELLS: int = 80
var _bag_filter: int = -1

## Panel margin from the screen edges (left/top/right). Smaller in portrait so
## the panel content fills more of the narrower screen.
const MARGIN_LANDSCAPE: float = 72.0
const MARGIN_PORTRAIT: float  = 28.0
const TOP_MARGIN_LANDSCAPE: float = 56.0
const TOP_MARGIN_PORTRAIT: float = 280.0
const GAP_ABOVE_HUD: float = 20.0
const MAX_WIDTH: float = 720.0
const MAX_HEIGHT_LANDSCAPE: float = 456.0
const PORTRAIT_PANEL_SCALE: float = 1.1

## Anatomical layout of the 7 equip slots inside the silhouette [Control].
## Positions are top-left corners of each [SLOT_SIZE] button.
const SLOT_LAYOUT: Dictionary = {
	ItemResource.EquipSlot.WEAPON:         Vector2(2, 140),
	ItemResource.EquipSlot.HELMET:         Vector2(72, 2),
	ItemResource.EquipSlot.CHESTPLATE:     Vector2(72, 64),
	ItemResource.EquipSlot.BRACELET_LEFT:  Vector2(2, 64),
	ItemResource.EquipSlot.BRACELET_RIGHT: Vector2(142, 64),
	ItemResource.EquipSlot.PANTS:          Vector2(72, 126),
	ItemResource.EquipSlot.BOOTS:          Vector2(72, 188),
}
const SLOT_LABELS: Dictionary = {
	ItemResource.EquipSlot.WEAPON:         "Weapon",
	ItemResource.EquipSlot.HELMET:         "Helmet",
	ItemResource.EquipSlot.CHESTPLATE:     "Chest",
	ItemResource.EquipSlot.BRACELET_LEFT:  "L.Bracelet",
	ItemResource.EquipSlot.BRACELET_RIGHT: "R.Bracelet",
	ItemResource.EquipSlot.PANTS:          "Pants",
	ItemResource.EquipSlot.BOOTS:          "Boots",
}

var _inv_service: InventoryService = null
var _hotbar_service: HotbarService = null
var _is_combat: bool = false
var _selected_hero_id: String = ""
var _heroes: Array[String] = []
## True when the window is taller than it is wide. Drives both this panel's
## own margins (via [method _reposition]) and its internal layout (stacked
## equipment+bag panes instead of side-by-side, in [method _rebuild]).
var _is_portrait: bool = false

## Rebuilt every [method _rebuild] — Control node the silhouette slot buttons live in.
var _silhouette: Control = null
## Rebuilt every [method _rebuild] — Label showing bag fullness ("Party Bag (n/30)").
var _bag_header: Label = null
## Rebuilt every [method _rebuild] — GridContainer holding the 30 bag cells.
var _bag_grid: GridContainer = null
## Shared toggle group for the hero portrait tabs.
var _hero_tab_group: ButtonGroup = ButtonGroup.new()
## On-demand overlay shown when inspecting a bag equipment item. Null when closed.
var _detail_overlay: Control = null


func _ready() -> void:
	_apply_dark_panel()
	_reposition()
	get_tree().root.size_changed.connect(_on_viewport_resized)


func _apply_dark_panel() -> void:
	pass


func _on_viewport_resized() -> void:
	var was_portrait: bool = _is_portrait
	_reposition()
	if visible and _is_portrait != was_portrait:
		_rebuild()  # orientation flipped while open — re-stack the panes


## Sizes and positions this panel so it never overlaps [code]%HUDBar[/code]
## (whose real height comes from [constant TacticsControls.HUD_HEIGHT_LANDSCAPE]/
## [constant TacticsControls.HUD_HEIGHT_PORTRAIT_RATIO]), and shrinks its side
## margins in portrait so the content fills more of the narrower screen.
func _reposition() -> void:
	clip_contents = true
	var view_size: Vector2 = Vector2(TacticsControls.layout_size())
	_is_portrait = view_size.y > view_size.x
	var bar_h: float = _hud_height(view_size)
	var top_m: float = TOP_MARGIN_PORTRAIT if _is_portrait else TOP_MARGIN_LANDSCAPE
	var margin: float = MARGIN_PORTRAIT if _is_portrait else MARGIN_LANDSCAPE
	var avail_h: float = maxf(1.0, view_size.y - bar_h - GAP_ABOVE_HUD - top_m)
	var card_w: float = minf(MAX_WIDTH, view_size.x - margin * 2.0)
	var card_h: float = avail_h if _is_portrait else minf(avail_h, MAX_HEIGHT_LANDSCAPE * TacticsControls.ui_scale())
	if _is_portrait:
		card_w = minf(card_w * PORTRAIT_PANEL_SCALE, view_size.x - margin * 2.0)
		card_h *= 0.95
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


## Shows the panel and rebuilds its contents from the current inventory state.
## [param default_hero_id] Hero to select initially (e.g. the currently selected
## combat pawn's expertise, lowercase). Falls back to the first roster hero.
func open(
		inv_service: InventoryService,
		hotbar_service: HotbarService,
		is_combat: bool,
		default_hero_id: String = ""
	) -> void:
	_inv_service = inv_service
	_hotbar_service = hotbar_service
	_is_combat = is_combat
	_heroes = _load_roster()
	if default_hero_id != "" and _heroes.has(default_hero_id):
		_selected_hero_id = default_hero_id
	elif not _heroes.has(_selected_hero_id):
		_selected_hero_id = _heroes[0] if not _heroes.is_empty() else ""
	_prepare_hotbar()
	_reposition()
	_rebuild()
	visible = true


## Hides the panel.
func close() -> void:
	_close_detail()
	visible = false


func refresh() -> void:
	if visible:
		_rebuild()


# ── Roster ───────────────────────────────────────────────────────────────────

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


# ── Build ────────────────────────────────────────────────────────────────────

func _rebuild() -> void:
	_close_detail()
	for child: Node in get_children():
		child.queue_free()

	var pad: MarginContainer = MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 24 if _is_portrait else 8)
	pad.add_theme_constant_override("margin_bottom", 20)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	add_child(pad)

	var outer: VBoxContainer = VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 6)
	pad.add_child(outer)

	_build_header(outer)

	if _inv_service == null:
		var err: Label = Label.new()
		err.text = "No inventory loaded."
		outer.add_child(err)
		return

	_build_hero_tabs(outer)

	var main_row: BoxContainer = VBoxContainer.new() if _is_portrait else HBoxContainer.new()
	main_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_row.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	main_row.add_theme_constant_override("separation", 8 if _is_portrait else 16)
	outer.add_child(main_row)

	_build_equipment_pane(main_row)
	_build_bag_pane(main_row)


func _build_header(outer: VBoxContainer) -> void:
	var header: HBoxContainer = HBoxContainer.new()
	outer.add_child(header)

	var title: Label = Label.new()
	title.text = "Inventory"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", TacticsControls.ui_font(18))
	header.add_child(title)

	if _inv_service:
		var fils: Label = Label.new()
		fils.text = "%d Fils" % _inv_service.get_fils()
		fils.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
		fils.add_theme_color_override("font_color", Color(0.95, 0.86, 0.4))
		header.add_child(fils)

	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(32, 32))
	close_btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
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
		tab.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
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


func _prepare_hotbar() -> void:
	if _hotbar_service == null or _inv_service == null or _selected_hero_id == "":
		return
	var spells: Array = []
	var stats_path: String = HERO_STATS_DIR + _selected_hero_id + ".tres"
	if ResourceLoader.exists(stats_path):
		var stats_res: StatsResource = load(stats_path) as StatsResource
		if stats_res:
			spells = ProgressService.unlocked_class_spells(stats_res.spells, _hero_level())
	if _inv_service.inventory.equipment.has(_selected_hero_id):
		var equipped: Dictionary = _inv_service.inventory.equipment[_selected_hero_id]
		for item: ItemResource in equipped.values():
			if item and item.granted_spell and not spells.has(item.granted_spell):
				spells.append(item.granted_spell)
	_hotbar_service.ensure_default(
		_selected_hero_id, spells, _inv_service.get_available_consumables())
	var paths: Array[String] = []
	for spell: SpellResource in spells:
		if spell and spell.resource_path != "":
			paths.append(spell.resource_path)
	_hotbar_service.remove_unavailable_spells(_selected_hero_id, paths)
	_hotbar_service.fill_unlocked_spells(_selected_hero_id, spells)


# ── Equipment pane (silhouette) ──────────────────────────────────────────────

func _build_equipment_pane(main_row: BoxContainer) -> void:
	var pane: VBoxContainer = VBoxContainer.new()
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if _is_portrait else Control.SIZE_EXPAND_FILL
	pane.size_flags_stretch_ratio = 0.0 if _is_portrait else 1.0
	pane.add_theme_constant_override("separation", 4)
	main_row.add_child(pane)

	var section_lbl: Label = Label.new()
	var hero_label: String = _selected_hero_id.capitalize()
	var selected_stats_path: String = HERO_STATS_DIR + _selected_hero_id + ".tres"
	if ResourceLoader.exists(selected_stats_path):
		var selected_stats: StatsResource = load(selected_stats_path) as StatsResource
		if selected_stats:
			hero_label = selected_stats.get_display_name()
	section_lbl.text = "── Equipment: %s ──" % hero_label
	section_lbl.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	section_lbl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	pane.add_child(section_lbl)
	if _inv_service:
		var prog: Dictionary = _inv_service.get_equipped_set_progress(_selected_hero_id)
		if str(prog.get("set_id", "")) != "":
			var set_lbl: Label = Label.new()
			set_lbl.text = "%s %d/%d" % [str(prog.get("name", "")), int(prog.get("count", 0)), int(prog.get("required", 7))]
			set_lbl.add_theme_font_size_override("font_size", TacticsControls.ui_font(12))
			set_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
			pane.add_child(set_lbl)

	_silhouette = Control.new()
	_silhouette.clip_contents = false
	_silhouette.custom_minimum_size = TacticsControls.ui_size(Vector2(196, 242)).round()
	if _is_portrait:
		var body_wrap: CenterContainer = CenterContainer.new()
		body_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_wrap.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pane.add_child(body_wrap)
		body_wrap.add_child(_silhouette)
	else:
		var body_row: HBoxContainer = HBoxContainer.new()
		body_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body_row.add_theme_constant_override("separation", 10)
		pane.add_child(body_row)
		_silhouette.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		body_row.add_child(_silhouette)
	_build_silhouette_slots()


func _build_silhouette_slots() -> void:
	for child: Node in _silhouette.get_children():
		child.queue_free()

	var equipped: Dictionary = {}
	if _inv_service.inventory.equipment.has(_selected_hero_id):
		equipped = _inv_service.inventory.equipment[_selected_hero_id]

	for slot: int in SLOT_LAYOUT.keys():
		var btn: Button = Button.new()
		var slot_size: Vector2 = TacticsControls.ui_size(SLOT_SIZE).round()
		btn.position = TacticsControls.ui_size(SLOT_LAYOUT[slot]).round()
		btn.custom_minimum_size = slot_size
		btn.size = slot_size
		_style_icon_slot(btn)

		var item: ItemResource = equipped[slot] as ItemResource if equipped.has(slot) else null
		if item:
			_apply_item_visual(btn, item)
			btn.tooltip_text = _describe_item(item) + "\n(click to unequip)"
			btn.pressed.connect(_on_slot_pressed.bind(slot))
		else:
			btn.text = SLOT_LABELS[slot]
			btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(10))
			btn.tooltip_text = SLOT_LABELS[slot] + " (empty)"
			btn.disabled = true

		_silhouette.add_child(btn)


func _on_slot_pressed(slot: int) -> void:
	if _inv_service.unequip(_selected_hero_id, slot):
		equipment_changed.emit(_selected_hero_id)
		_rebuild()


# ── Bag pane ─────────────────────────────────────────────────────────────────

func _build_bag_pane(main_row: BoxContainer) -> void:
	var pane: VBoxContainer = VBoxContainer.new()
	pane.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	pane.size_flags_stretch_ratio = 1.0
	pane.add_theme_constant_override("separation", 4)

	_bag_header = Label.new()
	_bag_header.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	_bag_header.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	if _is_portrait:
		_bag_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pane.add_child(_bag_header)

	var filters: HBoxContainer = HBoxContainer.new()
	filters.add_theme_constant_override("separation", 4)
	if _is_portrait:
		filters.alignment = BoxContainer.ALIGNMENT_CENTER
	pane.add_child(filters)
	for pair: Array in [[-1, "All"], [0, "Gear"], [1, "Use"], [2, "Mats"], [3, "Quest"]]:
		var fb: Button = Button.new()
		fb.text = str(pair[1])
		fb.toggle_mode = true
		fb.button_pressed = _bag_filter == int(pair[0])
		fb.custom_minimum_size = TacticsControls.ui_size(Vector2(48, 26))
		fb.add_theme_font_size_override("font_size", TacticsControls.ui_font(11))
		fb.pressed.connect(_on_filter_pressed.bind(int(pair[0])))
		filters.add_child(fb)

	_bag_grid = GridContainer.new()
	_bag_grid.columns = BAG_COLUMNS_PORTRAIT if _is_portrait else BAG_COLUMNS_LANDSCAPE
	_bag_grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_bag_grid.add_theme_constant_override("h_separation", 4)
	_bag_grid.add_theme_constant_override("v_separation", 4)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var cell_h: float = TacticsControls.ui_size(CELL_SIZE).y
	scroll.custom_minimum_size = Vector2(0, cell_h * (4.0 if _is_portrait else 2.0) + 16.0)
	_bag_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if _is_portrait else Control.SIZE_EXPAND_FILL
	var grid_pad: MarginContainer = MarginContainer.new()
	grid_pad.add_theme_constant_override("margin_left", 2)
	grid_pad.add_theme_constant_override("margin_right", 2)
	grid_pad.add_theme_constant_override("margin_top", 2)
	grid_pad.add_theme_constant_override("margin_bottom", 2)
	grid_pad.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if _is_portrait else Control.SIZE_EXPAND_FILL
	pane.add_child(scroll)
	scroll.add_child(grid_pad)
	grid_pad.add_child(_bag_grid)

	_build_bag_cells()
	if _is_portrait:
		var cols: int = BAG_COLUMNS_PORTRAIT
		var cell: Vector2 = TacticsControls.ui_size(CELL_SIZE)
		pane.custom_minimum_size.x = float(cols) * cell.x + float(cols - 1) * 4.0 + 8.0
		pane.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var row: HBoxContainer = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var left_pad: Control = Control.new()
		left_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var right_pad: Control = Control.new()
		right_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(left_pad)
		row.add_child(pane)
		row.add_child(right_pad)
		main_row.add_child(row)
	else:
		pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		main_row.add_child(pane)


func _build_bag_cells() -> void:
	for child: Node in _bag_grid.get_children():
		child.queue_free()

	var items: Array[ItemResource] = []
	for item: ItemResource in _inv_service.get_bag_items():
		if _bag_filter < 0 or int(item.item_type) == _bag_filter:
			items.append(item)
	_bag_header.text = "── Party Bag (%d/%d) ──" % [items.size(), InventoryService.MAX_BAG_STACKS]

	var total_cells: int = BAG_TOTAL_CELLS
	var cell_size: Vector2 = TacticsControls.ui_size(CELL_SIZE).round()
	for i: int in range(total_cells):
		var cell: Control = Control.new()
		cell.custom_minimum_size = cell_size
		cell.clip_contents = false
		var btn: Button = Button.new()
		btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_style_icon_slot(btn)
		cell.add_child(btn)

		if i < items.size():
			var item: ItemResource = items[i]
			var qty: int = _inv_service.get_quantity(item)
			_apply_item_visual(btn, item)
			var assigned_slot: int = -1
			if item.item_type == ItemResource.ItemType.CONSUMABLE and _hotbar_service:
				assigned_slot = _hotbar_service.find_slot(
					_selected_hero_id, "item", item.resource_path)
			btn.tooltip_text = _describe_item(item)
			if assigned_slot >= 0:
				btn.tooltip_text += "\nHotbar slot %d" % (assigned_slot + 1)
			elif item.item_type == ItemResource.ItemType.CONSUMABLE:
				btn.tooltip_text += "\nAssign to next empty hotbar slot"
			btn.pressed.connect(_on_bag_item_pressed.bind(item))
			if qty > 1:
				_add_qty_badge(cell, qty)
		else:
			btn.disabled = true
			btn.mouse_filter = Control.MOUSE_FILTER_IGNORE

		_bag_grid.add_child(cell)


func _on_filter_pressed(kind: int) -> void:
	_bag_filter = kind
	_rebuild()


func _on_bag_item_pressed(item: ItemResource) -> void:
	if item.item_type == ItemResource.ItemType.CONSUMABLE and _hotbar_service:
		if _hotbar_service.toggle_entry(_selected_hero_id, "item", item.resource_path):
			hotbar_changed.emit(_selected_hero_id)
			_rebuild()
		return
	_open_item_detail(item)


# ── Item detail overlay ──────────────────────────────────────────────────────

func _open_item_detail(item: ItemResource) -> void:
	_close_detail()
	var equipped: ItemResource = null
	if item.item_type == ItemResource.ItemType.EQUIPMENT:
		equipped = _inv_service.get_equipped(_selected_hero_id, item.equip_slot)
	_detail_overlay = _build_detail_overlay(item, equipped)
	add_child(_detail_overlay)


func _close_detail() -> void:
	if _detail_overlay and is_instance_valid(_detail_overlay):
		_detail_overlay.queue_free()
	_detail_overlay = null


func _confirm_equip(item: ItemResource) -> void:
	if _inv_service.equip(_selected_hero_id, item):
		equipment_changed.emit(_selected_hero_id)
	_close_detail()
	_rebuild()


func _open_set_preview(item: ItemResource) -> void:
	_close_detail()
	if item == null or item.set_id == "" or _inv_service == null:
		return
	_detail_overlay = _build_set_overlay(item.set_id)
	add_child(_detail_overlay)


func _confirm_equip_set(set_id: String) -> void:
	if _inv_service.equip_set(_selected_hero_id, set_id):
		equipment_changed.emit(_selected_hero_id)
	_close_detail()
	_rebuild()


func _build_set_overlay(set_id: String) -> Control:
	var overlay: Control = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(card)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	card.add_child(margin)

	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var title: Label = Label.new()
	title.text = _inv_service.get_set_name(set_id)
	title.add_theme_font_size_override("font_size", TacticsControls.ui_font(20))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

	var equipped_n: int = 0
	var owned_n: int = _inv_service.owned_set_piece_count(_selected_hero_id, set_id)
	for slot: int in InventoryService.ALL_EQUIP_SLOTS:
		if _inv_service.is_set_piece_equipped(_selected_hero_id, set_id, slot):
			equipped_n += 1
	var prog: Label = Label.new()
	prog.text = "Equipped %d/%d · Owned %d/%d" % [
		equipped_n, InventoryService.SET_PIECES_REQUIRED,
		owned_n, InventoryService.SET_PIECES_REQUIRED,
	]
	prog.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	prog.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(prog)

	var body: BoxContainer = VBoxContainer.new() if _is_portrait else HBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	col.add_child(body)

	var silhouette: Control = Control.new()
	silhouette.custom_minimum_size = TacticsControls.ui_size(Vector2(196, 242)).round()
	silhouette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sil_wrap: CenterContainer = CenterContainer.new()
	sil_wrap.add_child(silhouette)
	body.add_child(sil_wrap)
	_fill_set_silhouette(silhouette, set_id)

	var bonus_pane: VBoxContainer = VBoxContainer.new()
	bonus_pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bonus_pane.custom_minimum_size = TacticsControls.ui_size(Vector2(200, 0))
	bonus_pane.add_theme_constant_override("separation", 6)
	body.add_child(bonus_pane)

	var bonus_hdr: Label = Label.new()
	bonus_hdr.text = "Complete Set Bonus"
	bonus_hdr.add_theme_font_size_override("font_size", TacticsControls.ui_font(15))
	bonus_hdr.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	bonus_pane.add_child(bonus_hdr)

	var req: Label = Label.new()
	req.text = "Requires all %d pieces equipped" % InventoryService.SET_PIECES_REQUIRED
	req.add_theme_font_size_override("font_size", TacticsControls.ui_font(12))
	req.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	req.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bonus_pane.add_child(req)

	var bonus: Dictionary = _inv_service.get_set_bonus(set_id)
	if bonus.is_empty():
		var empty: Label = Label.new()
		empty.text = "No set bonus listed"
		empty.add_theme_font_size_override("font_size", TacticsControls.ui_font(14))
		bonus_pane.add_child(empty)
	else:
		for k: String in bonus.keys():
			var line: Label = Label.new()
			line.text = _bonus_line(k, bonus[k])
			line.add_theme_font_size_override("font_size", TacticsControls.ui_font(15))
			bonus_pane.add_child(line)

	var btns: HBoxContainer = HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 12)
	col.add_child(btns)

	var equip_all: Button = Button.new()
	equip_all.text = "Equip Set"
	equip_all.custom_minimum_size = TacticsControls.ui_size(Vector2(180, 40))
	equip_all.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	if owned_n < InventoryService.SET_PIECES_REQUIRED:
		equip_all.disabled = true
		equip_all.text = "Need all %d pieces" % InventoryService.SET_PIECES_REQUIRED
	elif not _inv_service.can_equip_set(_selected_hero_id, set_id):
		equip_all.disabled = true
		equip_all.text = "Need higher level"
	else:
		equip_all.pressed.connect(_confirm_equip_set.bind(set_id))
	btns.add_child(equip_all)

	var dismiss: Button = Button.new()
	dismiss.text = "Close"
	dismiss.custom_minimum_size = TacticsControls.ui_size(Vector2(120, 40))
	dismiss.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	dismiss.pressed.connect(_close_detail)
	btns.add_child(dismiss)

	return overlay


func _fill_set_silhouette(silhouette: Control, set_id: String) -> void:
	for slot: int in SLOT_LAYOUT.keys():
		var btn: Button = Button.new()
		var slot_size: Vector2 = TacticsControls.ui_size(SLOT_SIZE).round()
		btn.position = TacticsControls.ui_size(SLOT_LAYOUT[slot]).round()
		btn.custom_minimum_size = slot_size
		btn.size = slot_size
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_style_icon_slot(btn)
		var piece: ItemResource = _inv_service.load_set_piece(set_id, slot)
		if piece:
			_apply_item_visual(btn, piece)
			btn.tooltip_text = _describe_item(piece)
		else:
			btn.text = SLOT_LABELS[slot]
			btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(10))
		if _inv_service.is_set_piece_equipped(_selected_hero_id, set_id, slot):
			btn.modulate = Color.WHITE
		else:
			btn.modulate = Color(0.42, 0.42, 0.48)
		silhouette.add_child(btn)


func _bonus_line(stat_key: String, raw: Variant) -> String:
	var pretty: String = _pretty_stat_name(stat_key)
	if raw is float and abs(float(raw) - float(int(raw))) > 0.01:
		return "%+.1f %s" % [float(raw), pretty]
	return "%+d %s" % [int(raw), pretty]


func _build_detail_overlay(new_item: ItemResource, equipped: ItemResource) -> Control:
	var inspect_only: bool = new_item.item_type != ItemResource.ItemType.EQUIPMENT
	var replacing: bool = equipped != null and not inspect_only
	var overlay: Control = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(card)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	card.add_child(margin)

	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)

	var title: Label = Label.new()
	var slot_name: String = str(SLOT_LABELS.get(new_item.equip_slot, "Item"))
	if inspect_only:
		title.text = new_item.item_name
	else:
		title.text = ("Replace %s" % slot_name) if replacing else new_item.item_name
	title.add_theme_font_size_override("font_size", TacticsControls.ui_font(20))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

	var items_row: BoxContainer = VBoxContainer.new() if (_is_portrait and replacing) else HBoxContainer.new()
	items_row.add_theme_constant_override("separation", 20)
	col.add_child(items_row)

	if replacing:
		items_row.add_child(_build_item_card(equipped, "Currently equipped"))
		items_row.add_child(_build_item_card(new_item, "New item"))
	elif inspect_only:
		var cap: String = "Item"
		if new_item.item_type == ItemResource.ItemType.CONSUMABLE:
			cap = "Consumable"
		elif new_item.item_type == ItemResource.ItemType.CRAFTING:
			cap = "Material"
		elif new_item.item_type == ItemResource.ItemType.QUEST:
			cap = "Quest"
		items_row.add_child(_build_item_card(new_item, cap))
	else:
		items_row.add_child(_build_item_card(new_item, slot_name))

	var btns: BoxContainer = VBoxContainer.new() if _is_portrait else HBoxContainer.new()
	if btns is HBoxContainer:
		(btns as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	elif btns is VBoxContainer:
		(btns as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 8)
	col.add_child(btns)

	if not inspect_only:
		var confirm: Button = Button.new()
		confirm.text = "Replace" if replacing else "Equip"
		confirm.custom_minimum_size = TacticsControls.ui_size(Vector2(120, 40))
		confirm.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
		if _inv_service and not _inv_service.can_equip(_selected_hero_id, new_item):
			confirm.disabled = true
			confirm.text = "Need lv %d" % new_item.min_level
		else:
			confirm.pressed.connect(_confirm_equip.bind(new_item))
		btns.add_child(confirm)
		if new_item.set_id != "":
			var set_btn: Button = Button.new()
			set_btn.text = "Show Set Bonus"
			set_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(140, 40))
			set_btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
			set_btn.pressed.connect(_open_set_preview.bind(new_item))
			btns.add_child(set_btn)

	var dismiss: Button = Button.new()
	dismiss.text = "Close" if inspect_only else "Cancel"
	dismiss.custom_minimum_size = TacticsControls.ui_size(Vector2(120, 40))
	dismiss.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	dismiss.pressed.connect(_close_detail)
	btns.add_child(dismiss)

	return overlay


func _build_item_card(item: ItemResource, caption: String) -> Control:
	var pane: VBoxContainer = VBoxContainer.new()
	pane.custom_minimum_size = TacticsControls.ui_size(Vector2(240, 0))
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.add_theme_constant_override("separation", 8)

	var cap: Label = Label.new()
	cap.text = caption
	cap.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	cap.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pane.add_child(cap)

	var icon_wrap: CenterContainer = CenterContainer.new()
	pane.add_child(icon_wrap)
	if item.icon != "" and ResourceLoader.exists(item.icon):
		var icon: TextureRect = TextureRect.new()
		icon.custom_minimum_size = TacticsControls.ui_size(Vector2(128, 128))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = load(item.icon)
		icon_wrap.add_child(icon)
	else:
		var fallback: Label = Label.new()
		fallback.text = item.item_name
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fallback.custom_minimum_size = TacticsControls.ui_size(Vector2(128, 128))
		fallback.autowrap_mode = TextServer.AUTOWRAP_WORD
		icon_wrap.add_child(fallback)

	var name_lbl: Label = Label.new()
	name_lbl.text = item.item_name
	name_lbl.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pane.add_child(name_lbl)

	if item.description != "":
		var desc: Label = Label.new()
		desc.text = item.description
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = TacticsControls.ui_size(Vector2(220, 0))
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pane.add_child(desc)

	var effects: Label = Label.new()
	effects.text = _item_effects_text(item)
	effects.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effects.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pane.add_child(effects)

	return pane


func _item_effects_text(item: ItemResource) -> String:
	var lines: Array[String] = []
	if item.min_level > 1:
		lines.append("Requires lv %d" % item.min_level)
	if item.set_id != "" and _inv_service:
		lines.append("Set: %s" % _inv_service.get_set_name(item.set_id))
	if item.item_type == ItemResource.ItemType.EQUIPMENT:
		for k: String in item.stat_modifiers.keys():
			var delta: int = int(item.stat_modifiers[k])
			var sign: String = "+" if delta >= 0 else ""
			lines.append("%s%d %s" % [sign, delta, _pretty_stat_name(k)])
		if item.granted_spell:
			lines.append("Grants spell: %s" % item.granted_spell.spell_name)
	elif item.item_type == ItemResource.ItemType.CONSUMABLE:
		if item.ap_cost > 0:
			lines.append("%d AP to use" % item.ap_cost)
		if item.effect_type == ItemResource.EffectType.RESTORE:
			lines.append("+%d MP" % item.mp_amount)
			lines.append("+%d AP" % item.ap_amount)
		elif item.effect_type == ItemResource.EffectType.HEAL:
			lines.append("+%d HP" % item.heal_amount)
		elif item.effect_type == ItemResource.EffectType.SHIELD:
			lines.append("+%d Shield" % item.shield_amount)
		elif item.effect_type == ItemResource.EffectType.DAMAGE:
			lines.append("%d Damage" % item.damage)
	if lines.is_empty():
		return "No stat effects"
	return "\n".join(lines)


func _pretty_stat_name(stat_key: String) -> String:
	match stat_key:
		"max_health":
			return "HP"
		"vitality":
			return "Vitality"
		"strength":
			return "Strength"
		"agility":
			return "Agility"
		"intelligence":
			return "Intelligence"
		"wisdom":
			return "Wisdom"
		"movement":
			return "Movement"
		"mp_max":
			return "MP"
		"ap_max":
			return "AP"
		"power":
			return "Power"
		"cast_range", "range":
			return "Range"
		"resist_physical":
			return "Physical Resist"
		"resist_earth":
			return "Earth Resist"
		"resist_water":
			return "Water Resist"
		"resist_fire":
			return "Fire Resist"
		"resist_air":
			return "Air Resist"
		"crit_rate":
			return "Crit Rate"
		"crit_damage":
			return "Crit Damage"
		_:
			return stat_key.replace("_", " ").capitalize()


# ── Shared helpers ───────────────────────────────────────────────────────────

## `chr_pawn_*.png` character sheets are a vertical 2-frame stack (matches
## [code]Sprite3D.vframes = 2[/code] on [code]pawn.tscn[/code]'s Character node,
## used by both combat and exploration pawns) — frame 0 (top half) is the
## front-facing view, used here as a single-face portrait instead of the whole
## uncropped sheet.
const PORTRAIT_SHEET_VFRAMES: int = 2
const PORTRAIT_SHEET_FRONT_FRAME: int = 0

## Returns an [AtlasTexture] cropped to just the front-facing frame of a
## [code]chr_pawn_*.png[/code] sheet, suitable for use as a portrait icon
## (e.g. a hero tab button) instead of showing the whole multi-frame sheet.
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


func _style_icon_slot(btn: Button) -> void:
	btn.expand_icon = true
	btn.clip_text = true
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_constant_override("icon_max_width", 0)
	btn.add_theme_constant_override("h_separation", 0)
	for kind: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		btn.add_theme_stylebox_override(kind, _item_slot_stylebox(kind))


func _add_qty_badge(cell: Control, qty: int) -> void:
	var strip: CenterContainer = CenterContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.anchor_left = 0.0
	strip.anchor_right = 1.0
	strip.anchor_top = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_top = -20.0 if _is_portrait else -14.0
	strip.offset_bottom = -2.0
	strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	cell.add_child(strip)
	var badge: PanelContainer = PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.11, 0.16, 0.94)
	style.border_color = Color(0.89, 0.81, 0.58, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 5
	style.content_margin_right = 5
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	badge.add_theme_stylebox_override("panel", style)
	strip.add_child(badge)
	var lbl: Label = Label.new()
	lbl.text = str(qty)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14 if _is_portrait else 10)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.88, 0.62))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(lbl)


func _item_slot_stylebox(kind: String) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	match kind:
		"hover":
			sb.bg_color = Color(0.14, 0.13, 0.18, 0.96)
		"pressed":
			sb.bg_color = Color(0.18, 0.16, 0.12, 0.96)
		"disabled":
			sb.bg_color = Color(0.07, 0.07, 0.09, 0.75)
		_:
			sb.bg_color = Color(0.08, 0.08, 0.10, 0.95)
	sb.border_color = Color(0.89, 0.81, 0.58, 0.9)
	var bw: int = 3 if _is_portrait else 2
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(2)
	sb.anti_aliasing = false
	sb.content_margin_left = bw
	sb.content_margin_top = bw
	sb.content_margin_right = bw
	sb.content_margin_bottom = bw
	return sb


func _apply_item_visual(btn: Button, item: ItemResource) -> void:
	if item.icon != "" and ResourceLoader.exists(item.icon):
		btn.text = ""
		btn.icon = load(item.icon)
	else:
		btn.icon = null
		btn.text = item.item_name
		btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(9))
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD


func _describe_item(item: ItemResource) -> String:
	var lines: Array[String] = [item.item_name]
	if item.item_type == ItemResource.ItemType.EQUIPMENT:
		lines.append("[%s]" % SLOT_LABELS.get(item.equip_slot, "?"))
		for k: String in item.stat_modifiers.keys():
			lines.append("+%s %s" % [item.stat_modifiers[k], k])
		if item.granted_spell:
			lines.append("✦ " + item.granted_spell.spell_name)
	else:
		var effect_name: String = ItemResource.EffectType.keys()[item.effect_type]
		if item.effect_type == ItemResource.EffectType.RESTORE:
			lines.append("+%d MP  +%d AP" % [item.mp_amount, item.ap_amount])
		else:
			lines.append("%d AP · %s" % [item.ap_cost, effect_name])
	if item.description != "":
		lines.append(item.description)
	return "\n".join(lines)


func _hero_level() -> int:
	var main: Node = get_tree().get_root().get_child(0) if get_tree() else null
	if main and main.get("progress_service") is ProgressService:
		return (main.progress_service as ProgressService).get_level(_selected_hero_id)
	return 0
