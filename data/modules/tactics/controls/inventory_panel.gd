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
const MARGIN_LANDSCAPE: float = 48.0
const MARGIN_PORTRAIT: float  = 12.0
## Extra gap kept between the panel's bottom edge and the top of the HUDBar,
## so the panel never overlaps the bottom action bar.
const GAP_ABOVE_HUD: float = 12.0

## Anatomical layout of the 7 equip slots inside the silhouette [Control].
## Positions are top-left corners of each [SLOT_SIZE] button.
const SLOT_LAYOUT: Dictionary = {
	ItemResource.EquipSlot.WEAPON:         Vector2(2, 108),
	ItemResource.EquipSlot.HELMET:         Vector2(80, 2),
	ItemResource.EquipSlot.CHESTPLATE:     Vector2(80, 64),
	ItemResource.EquipSlot.BRACELET_LEFT:  Vector2(22, 64),
	ItemResource.EquipSlot.BRACELET_RIGHT: Vector2(138, 64),
	ItemResource.EquipSlot.PANTS:          Vector2(80, 126),
	ItemResource.EquipSlot.BOOTS:          Vector2(80, 188),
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
var _progress_service: ProgressService = null
var _is_combat: bool = false
var _selected_hero_id: String = ""
var _heroes: Array[String] = []
## True when the window is taller than it is wide. Drives both this panel's
## own margins (via [method _reposition]) and its internal layout (stacked
## equipment+bag panes instead of side-by-side, in [method _rebuild]).
var _is_portrait: bool = false

## Rebuilt every [method _rebuild] — Control node the silhouette slot buttons live in.
var _silhouette: Control = null
## Rebuilt every [method _rebuild] — Label showing the active hero's live-computed stats.
var _stats_label: Label = null
var _xp_level_label: Label = null
var _xp_bar: ProgressBar = null
var _xp_text: Label = null
## Rebuilt every [method _rebuild] — Label showing bag fullness ("Party Bag (n/30)").
var _bag_header: Label = null
## Rebuilt every [method _rebuild] — GridContainer holding the 30 bag cells.
var _bag_grid: GridContainer = null
## Shared toggle group for the hero portrait tabs.
var _hero_tab_group: ButtonGroup = ButtonGroup.new()
## On-demand overlay shown when inspecting a bag equipment item. Null when closed.
var _detail_overlay: Control = null


func _ready() -> void:
	_reposition()
	get_tree().root.size_changed.connect(_on_viewport_resized)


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
	var win_size: Vector2i = DisplayServer.window_get_size()
	_is_portrait = win_size.y > win_size.x

	var bar_h: float = TacticsControls.HUD_HEIGHT_LANDSCAPE
	if _is_portrait:
		bar_h = floor(win_size.y * TacticsControls.HUD_HEIGHT_PORTRAIT_RATIO)

	var avail_h: float = maxf(1.0, float(win_size.y) - bar_h - GAP_ABOVE_HUD)
	var center_y: float = (avail_h * 0.5) / float(win_size.y)
	var margin: float = MARGIN_PORTRAIT if _is_portrait else MARGIN_LANDSCAPE
	var card_w: float = minf(920.0, float(win_size.x) - margin * 2.0)
	var card_h: float = minf(avail_h - 16.0, 640.0 if _is_portrait else 400.0)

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


## Shows the panel and rebuilds its contents from the current inventory state.
## [param default_hero_id] Hero to select initially (e.g. the currently selected
## combat pawn's expertise, lowercase). Falls back to the first roster hero.
func open(inv_service: InventoryService, is_combat: bool, default_hero_id: String = "") -> void:
	_inv_service = inv_service
	_progress_service = null
	var main: Node = get_tree().root.get_child(0) if get_tree() else null
	if main and main.get("progress_service") is ProgressService:
		_progress_service = main.progress_service
	_is_combat = is_combat
	_heroes = _load_roster()
	if default_hero_id != "" and _heroes.has(default_hero_id):
		_selected_hero_id = default_hero_id
	elif not _heroes.has(_selected_hero_id):
		_selected_hero_id = _heroes[0] if not _heroes.is_empty() else ""
	_reposition()
	_rebuild()
	visible = true


## Hides the panel.
func close() -> void:
	_close_detail()
	visible = false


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


## Builds a temporary, off-tree [Stats] snapshot for [param hero_id]: base stats
## from [code]hero/{hero_id}.tres[/code] layered with current equipment. Used both
## for the read-out in this panel and doesn't touch any live spawned pawn.
## Caller must call [code].free()[/code] on the result when done.
func _compute_preview_stats(hero_id: String) -> Stats:
	var preview: Stats = Stats.new()
	var base_path: String = HERO_STATS_DIR + hero_id + ".tres"
	if ResourceLoader.exists(base_path):
		var base_stats: StatsResource = load(base_path) as StatsResource
		if base_stats:
			preview.import_stats(base_stats)
	if _inv_service:
		preview.apply_equipment(_inv_service)
	return preview


# ── Build ────────────────────────────────────────────────────────────────────

func _rebuild() -> void:
	_close_detail()
	for child: Node in get_children():
		child.queue_free()

	var pad: MarginContainer = MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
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

	# Landscape: equipment + bag side-by-side. Portrait: stacked so each pane
	# gets the full screen width instead of being squeezed horizontally.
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
	_rebuild()


# ── Equipment pane (silhouette + stats) ──────────────────────────────────────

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
	section_lbl.add_theme_font_size_override("font_size", 13)
	section_lbl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	pane.add_child(section_lbl)

	var body_row: HBoxContainer = HBoxContainer.new()
	body_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_row.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	body_row.add_theme_constant_override("separation", 10)
	pane.add_child(body_row)

	_silhouette = Control.new()
	_silhouette.custom_minimum_size = Vector2(192, 242)
	_silhouette.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body_row.add_child(_silhouette)
	_build_silhouette_slots()

	var stats_col: VBoxContainer = VBoxContainer.new()
	stats_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_col.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	stats_col.add_theme_constant_override("separation", 6)
	body_row.add_child(stats_col)

	var stats_title: Label = Label.new()
	stats_title.text = "Stats"
	stats_title.add_theme_font_size_override("font_size", 13)
	stats_title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	stats_col.add_child(stats_title)

	_stats_label = Label.new()
	_stats_label.add_theme_font_size_override("font_size", 12)
	stats_col.add_child(_stats_label)

	_xp_level_label = Label.new()
	_xp_level_label.add_theme_font_size_override("font_size", 13)
	_xp_level_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	stats_col.add_child(_xp_level_label)

	var xp_row: HBoxContainer = HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	stats_col.add_child(xp_row)

	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(80, 12)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.show_percentage = false
	_xp_bar.add_theme_stylebox_override("fill", _make_flat_style(Color(0.85, 0.68, 0.18, 1)))
	_xp_bar.add_theme_stylebox_override("background", _make_flat_style(Color(0.15, 0.15, 0.15, 1)))
	_xp_bar.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	xp_row.add_child(_xp_bar)

	_xp_text = Label.new()
	_xp_text.add_theme_font_size_override("font_size", 11)
	_xp_text.add_theme_color_override("font_color", Color(0.88, 0.88, 0.88, 1))
	xp_row.add_child(_xp_text)

	_refresh_stats_label()


func _build_silhouette_slots() -> void:
	for child: Node in _silhouette.get_children():
		child.queue_free()

	var equipped: Dictionary = {}
	if _inv_service.inventory.equipment.has(_selected_hero_id):
		equipped = _inv_service.inventory.equipment[_selected_hero_id]

	for slot: int in SLOT_LAYOUT.keys():
		var btn: Button = Button.new()
		btn.position = SLOT_LAYOUT[slot]
		btn.custom_minimum_size = SLOT_SIZE
		btn.size = SLOT_SIZE
		btn.expand_icon = true

		var item: ItemResource = equipped[slot] as ItemResource if equipped.has(slot) else null
		if item:
			_apply_item_visual(btn, item)
			btn.tooltip_text = _describe_item(item) + "\n(click to unequip)"
			btn.pressed.connect(_on_slot_pressed.bind(slot))
		else:
			btn.text = SLOT_LABELS[slot]
			btn.add_theme_font_size_override("font_size", 10)
			btn.tooltip_text = SLOT_LABELS[slot] + " (empty)"
			btn.disabled = true

		_silhouette.add_child(btn)


func _on_slot_pressed(slot: int) -> void:
	if _inv_service.unequip(_selected_hero_id, slot):
		equipment_changed.emit(_selected_hero_id)
		_rebuild()


func _refresh_stats_label() -> void:
	var preview: Stats = _compute_preview_stats(_selected_hero_id)
	var lines: Array[String] = [
		"HP:        %d" % preview.max_health,
		"Attack:    %d" % preview.attack_power,
		"Atk Range: %d" % preview.attack_range,
		"Movement:  %d" % preview.movement,
		"MP:        %d" % preview.mp_max,
		"AP:        %d" % preview.ap_max,
		"Spells:    %d" % preview.spells.size(),
	]
	_stats_label.text = "\n".join(lines)
	preview.free()
	_refresh_xp_bar()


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
	return style


# ── Bag pane ─────────────────────────────────────────────────────────────────

func _build_bag_pane(main_row: BoxContainer) -> void:
	var pane: VBoxContainer = VBoxContainer.new()
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	pane.size_flags_stretch_ratio = 1.0
	pane.add_theme_constant_override("separation", 4)
	main_row.add_child(pane)

	_bag_header = Label.new()
	_bag_header.add_theme_font_size_override("font_size", 13)
	_bag_header.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	pane.add_child(_bag_header)

	_bag_grid = GridContainer.new()
	_bag_grid.columns = BAG_COLUMNS_PORTRAIT if _is_portrait else BAG_COLUMNS_LANDSCAPE
	_bag_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bag_grid.size_flags_vertical   = Control.SIZE_SHRINK_BEGIN
	_bag_grid.add_theme_constant_override("h_separation", 4)
	_bag_grid.add_theme_constant_override("v_separation", 4)
	pane.add_child(_bag_grid)

	_build_bag_cells()


func _build_bag_cells() -> void:
	for child: Node in _bag_grid.get_children():
		child.queue_free()

	var items: Array[ItemResource] = _inv_service.get_bag_items()
	_bag_header.text = "── Party Bag (%d/%d) ──" % [items.size(), InventoryService.MAX_BAG_STACKS]

	var total_cells: int = BAG_TOTAL_CELLS
	for i: int in range(total_cells):
		var btn: Button = Button.new()
		btn.custom_minimum_size = CELL_SIZE
		btn.expand_icon = true

		if i < items.size():
			var item: ItemResource = items[i]
			var qty: int = _inv_service.get_quantity(item)
			_apply_item_visual(btn, item)
			if qty > 1:
				btn.text = "×%d" % qty
				btn.add_theme_font_size_override("font_size", 10)
			btn.tooltip_text = _describe_item(item)
			btn.pressed.connect(_on_bag_item_pressed.bind(item))
		else:
			btn.disabled = true
			btn.mouse_filter = Control.MOUSE_FILTER_IGNORE

		_bag_grid.add_child(btn)


func _on_bag_item_pressed(item: ItemResource) -> void:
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
	title.add_theme_font_size_override("font_size", 20)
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
		confirm.custom_minimum_size = Vector2(120, 40)
		confirm.pressed.connect(_confirm_equip.bind(new_item))
		btns.add_child(confirm)

	var dismiss: Button = Button.new()
	dismiss.text = "Close" if inspect_only else "Cancel"
	dismiss.custom_minimum_size = Vector2(120, 40)
	dismiss.pressed.connect(_close_detail)
	btns.add_child(dismiss)

	return overlay


func _build_item_card(item: ItemResource, caption: String) -> Control:
	var pane: VBoxContainer = VBoxContainer.new()
	pane.custom_minimum_size = Vector2(240, 0)
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.add_theme_constant_override("separation", 8)

	var cap: Label = Label.new()
	cap.text = caption
	cap.add_theme_font_size_override("font_size", 13)
	cap.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pane.add_child(cap)

	var icon_wrap: CenterContainer = CenterContainer.new()
	pane.add_child(icon_wrap)
	if item.icon != "" and ResourceLoader.exists(item.icon):
		var icon: TextureRect = TextureRect.new()
		icon.custom_minimum_size = Vector2(96, 96)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = load(item.icon)
		icon_wrap.add_child(icon)
	else:
		var fallback: Label = Label.new()
		fallback.text = item.item_name
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fallback.custom_minimum_size = Vector2(96, 96)
		fallback.autowrap_mode = TextServer.AUTOWRAP_WORD
		icon_wrap.add_child(fallback)

	var name_lbl: Label = Label.new()
	name_lbl.text = item.item_name
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pane.add_child(name_lbl)

	if item.description != "":
		var desc: Label = Label.new()
		desc.text = item.description
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(220, 0)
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
		"attack_power":
			return "Attack"
		"attack_range":
			return "Atk Range"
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


## Sets [param btn]'s icon to [param item]'s icon texture if available, else
## falls back to a short text label (item name).
func _apply_item_visual(btn: Button, item: ItemResource) -> void:
	if item.icon != "" and ResourceLoader.exists(item.icon):
		btn.icon = load(item.icon)
	else:
		btn.text = item.item_name
		btn.add_theme_font_size_override("font_size", 9)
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
