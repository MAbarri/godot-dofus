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
const FALLBACK_ROSTER: Array[String] = ["archer", "chemist", "cleric", "knight"]
const ROSTER_PATH: String = "res://data/models/world/stats/player_roster.json"
const HERO_STATS_DIR: String = "res://data/models/world/stats/hero/"

const SLOT_SIZE: Vector2 = Vector2(52, 52)
const CELL_SIZE: Vector2 = Vector2(44, 44)
## Bag grid column count — landscape gets a wide 6×5 grid, portrait a taller
## 5×6 grid (same 30-cell total), mirroring the spell hotbar's landscape/portrait
## column swap so the grid fills the available shape well in both orientations.
const BAG_COLUMNS_LANDSCAPE: int = 6
const BAG_COLUMNS_PORTRAIT: int  = 5
const BAG_TOTAL_CELLS: int = 30

## Panel margin from the screen edges (left/top/right). Smaller in portrait so
## the panel content fills more of the narrower screen.
const MARGIN_LANDSCAPE: float = 72.0
const MARGIN_PORTRAIT: float  = 28.0
const TOP_MARGIN_LANDSCAPE: float = 20.0
const TOP_MARGIN_PORTRAIT: float = 280.0
const GAP_ABOVE_HUD: float = 20.0
const MAX_WIDTH: float = 720.0
const MAX_HEIGHT_LANDSCAPE: float = 456.0
const MAX_HEIGHT_PORTRAIT: float = 536.0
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
	var view_size: Vector2 = get_viewport_rect().size
	_is_portrait = view_size.y > view_size.x
	var bar_h: float = _hud_height(view_size)
	var top_m: float = TOP_MARGIN_PORTRAIT if _is_portrait else TOP_MARGIN_LANDSCAPE
	var margin: float = MARGIN_PORTRAIT if _is_portrait else MARGIN_LANDSCAPE
	var avail_h: float = maxf(1.0, view_size.y - bar_h - GAP_ABOVE_HUD - top_m)
	var max_h: float = MAX_HEIGHT_PORTRAIT if _is_portrait else MAX_HEIGHT_LANDSCAPE
	var card_w: float = minf(MAX_WIDTH, view_size.x - margin * 2.0)
	var card_h: float = minf(avail_h, max_h)
	if _is_portrait:
		card_w = minf(card_w * PORTRAIT_PANEL_SCALE, view_size.x - margin * 2.0)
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
			spells = stats_res.spells.duplicate()
	if _inv_service.inventory.equipment.has(_selected_hero_id):
		var equipped: Dictionary = _inv_service.inventory.equipment[_selected_hero_id]
		for item: ItemResource in equipped.values():
			if item and item.granted_spell and not spells.has(item.granted_spell):
				spells.append(item.granted_spell)
	_hotbar_service.ensure_default(
		_selected_hero_id, spells, _inv_service.get_available_consumables())


# ── Equipment pane (silhouette) ──────────────────────────────────────────────

func _build_equipment_pane(main_row: BoxContainer) -> void:
	var pane: VBoxContainer = VBoxContainer.new()
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	pane.size_flags_stretch_ratio = 1.0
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

	_silhouette = Control.new()
	_silhouette.custom_minimum_size = TacticsControls.ui_size(Vector2(196, 242))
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
		var slot_size: Vector2 = TacticsControls.ui_size(SLOT_SIZE)
		btn.position = TacticsControls.ui_size(SLOT_LAYOUT[slot])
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
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	pane.size_flags_stretch_ratio = 1.0
	pane.add_theme_constant_override("separation", 4)
	main_row.add_child(pane)

	_bag_header = Label.new()
	_bag_header.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	_bag_header.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	pane.add_child(_bag_header)

	_bag_grid = GridContainer.new()
	_bag_grid.columns = BAG_COLUMNS_PORTRAIT if _is_portrait else BAG_COLUMNS_LANDSCAPE
	_bag_grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_bag_grid.add_theme_constant_override("h_separation", 4)
	_bag_grid.add_theme_constant_override("v_separation", 4)
	if _is_portrait:
		_bag_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var wrap: CenterContainer = CenterContainer.new()
		wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wrap.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pane.add_child(wrap)
		wrap.add_child(_bag_grid)
	else:
		_bag_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pane.add_child(_bag_grid)

	_build_bag_cells()


func _build_bag_cells() -> void:
	for child: Node in _bag_grid.get_children():
		child.queue_free()

	var items: Array[ItemResource] = _inv_service.get_bag_items()
	_bag_header.text = "── Party Bag (%d/%d) ──" % [items.size(), InventoryService.MAX_BAG_STACKS]

	var total_cells: int = BAG_TOTAL_CELLS
	var cell_size: Vector2 = TacticsControls.ui_size(CELL_SIZE)
	for i: int in range(total_cells):
		var cell: Control = Control.new()
		cell.custom_minimum_size = cell_size
		var btn: Button = Button.new()
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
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
		items_row.add_child(_build_item_card(new_item, "Consumable"))
	else:
		items_row.add_child(_build_item_card(new_item, slot_name))

	var btns: HBoxContainer = HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 12)
	col.add_child(btns)

	if not inspect_only:
		var confirm: Button = Button.new()
		confirm.text = "Replace" if replacing else "Equip"
		confirm.custom_minimum_size = TacticsControls.ui_size(Vector2(120, 40))
		confirm.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
		confirm.pressed.connect(_confirm_equip.bind(new_item))
		btns.add_child(confirm)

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
		icon.custom_minimum_size = TacticsControls.ui_size(Vector2(96, 96))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = load(item.icon)
		icon_wrap.add_child(icon)
	else:
		var fallback: Label = Label.new()
		fallback.text = item.item_name
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fallback.custom_minimum_size = TacticsControls.ui_size(Vector2(96, 96))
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
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_constant_override("icon_max_width", 0)
	btn.add_theme_constant_override("h_separation", 0)
	for kind: String in ["normal", "hover", "pressed", "disabled"]:
		var base: StyleBox = btn.get_theme_stylebox(kind)
		if base == null:
			continue
		var sb: StyleBox = base.duplicate()
		sb.content_margin_left = 3
		sb.content_margin_right = 3
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		btn.add_theme_stylebox_override(kind, sb)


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


func _apply_item_visual(btn: Button, item: ItemResource) -> void:
	if item.icon != "" and ResourceLoader.exists(item.icon):
		btn.icon = load(item.icon)
	else:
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
