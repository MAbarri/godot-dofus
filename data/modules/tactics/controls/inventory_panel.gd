class_name InventoryPanel
extends PanelContainer
## Full-screen popup showing a hero's equipment silhouette + the shared party bag.
##
## Opened/closed by the "Inventory" button in the Actions section of the HUDBar.
## Lets the player pick which party hero to inspect (portrait tabs), see their 7
## equip slots laid out in a humanoid silhouette, and browse a 30-slot bag grid.
## Clicking an equipment item in the bag grid equips it on the active hero
## (swapping out whatever was there back into the bag). Clicking a filled equip
## slot unequips it back into the bag. Stats update immediately on every change.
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

const SLOT_SIZE: Vector2 = Vector2(72, 72)
const CELL_SIZE: Vector2 = Vector2(56, 56)
## Bag grid column count — landscape gets a wide 6×5 grid, portrait a taller
## 5×6 grid (same 30-cell total), mirroring the spell hotbar's landscape/portrait
## column swap so the grid fills the available shape well in both orientations.
const BAG_COLUMNS_LANDSCAPE: int = 6
const BAG_COLUMNS_PORTRAIT: int  = 5
const BAG_TOTAL_CELLS: int = 30

## Panel margin from the screen edges (left/top/right). Smaller in portrait so
## the panel content fills more of the narrower screen.
const MARGIN_LANDSCAPE: float = 40.0
const MARGIN_PORTRAIT: float  = 12.0
## Extra gap kept between the panel's bottom edge and the top of the HUDBar,
## so the panel never overlaps the bottom action bar.
const GAP_ABOVE_HUD: float = 12.0

## Anatomical layout of the 7 equip slots inside the silhouette [Control].
## Positions are top-left corners of each [SLOT_SIZE] button.
const SLOT_LAYOUT: Dictionary = {
	ItemResource.EquipSlot.WEAPON:         Vector2(4, 150),
	ItemResource.EquipSlot.HELMET:         Vector2(110, 4),
	ItemResource.EquipSlot.CHESTPLATE:     Vector2(110, 90),
	ItemResource.EquipSlot.BRACELET_LEFT:  Vector2(30, 90),
	ItemResource.EquipSlot.BRACELET_RIGHT: Vector2(190, 90),
	ItemResource.EquipSlot.PANTS:          Vector2(110, 176),
	ItemResource.EquipSlot.BOOTS:          Vector2(110, 262),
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
## Rebuilt every [method _rebuild] — Label showing bag fullness ("Party Bag (n/30)").
var _bag_header: Label = null
## Rebuilt every [method _rebuild] — GridContainer holding the 30 bag cells.
var _bag_grid: GridContainer = null
## Shared toggle group for the hero portrait tabs.
var _hero_tab_group: ButtonGroup = ButtonGroup.new()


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
	var win_size: Vector2i = DisplayServer.window_get_size()
	_is_portrait = win_size.y > win_size.x

	var bar_h: float = TacticsControls.HUD_HEIGHT_LANDSCAPE
	if _is_portrait:
		bar_h = floor(win_size.y * TacticsControls.HUD_HEIGHT_PORTRAIT_RATIO)

	var margin: float = MARGIN_PORTRAIT if _is_portrait else MARGIN_LANDSCAPE

	anchor_left   = 0.0
	anchor_top    = 0.0
	anchor_right  = 1.0
	anchor_bottom = 1.0
	offset_left   = margin
	offset_top    = margin
	offset_right  = -margin
	offset_bottom = -(bar_h + GAP_ABOVE_HUD)


## Shows the panel and rebuilds its contents from the current inventory state.
## [param default_hero_id] Hero to select initially (e.g. the currently selected
## combat pawn's expertise, lowercase). Falls back to the first roster hero.
func open(inv_service: InventoryService, is_combat: bool, default_hero_id: String = "") -> void:
	_inv_service = inv_service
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
	for child: Node in get_children():
		child.queue_free()

	var outer: VBoxContainer = VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 10)
	add_child(outer)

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
	main_row.add_theme_constant_override("separation", 12 if _is_portrait else 24)
	outer.add_child(main_row)

	_build_equipment_pane(main_row)
	_build_bag_pane(main_row)


func _build_header(outer: VBoxContainer) -> void:
	var header: HBoxContainer = HBoxContainer.new()
	outer.add_child(header)

	var title: Label = Label.new()
	title.text = "Inventory"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	header.add_child(title)

	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(40, 40)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)


func _build_hero_tabs(outer: VBoxContainer) -> void:
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	outer.add_child(tabs)

	for hero_id: String in _heroes:
		var tab: Button = Button.new()
		tab.text = hero_id.capitalize()
		tab.toggle_mode = true
		tab.button_pressed = (hero_id == _selected_hero_id)
		tab.button_group = _hero_tab_group
		tab.custom_minimum_size = Vector2(100, 36)
		var sprite_path: String = "res://assets/textures/actor/character/chr_pawn_%s.png" % hero_id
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
	pane.add_theme_constant_override("separation", 8)
	main_row.add_child(pane)

	var section_lbl: Label = Label.new()
	section_lbl.text = "── Equipment: %s ──" % _selected_hero_id.capitalize()
	section_lbl.add_theme_font_size_override("font_size", 15)
	section_lbl.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	pane.add_child(section_lbl)

	var body_row: HBoxContainer = HBoxContainer.new()
	body_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_row.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	body_row.add_theme_constant_override("separation", 16)
	pane.add_child(body_row)

	_silhouette = Control.new()
	_silhouette.custom_minimum_size = Vector2(266, 340)
	_silhouette.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body_row.add_child(_silhouette)
	_build_silhouette_slots()

	var stats_col: VBoxContainer = VBoxContainer.new()
	stats_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_col.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	body_row.add_child(stats_col)

	var stats_title: Label = Label.new()
	stats_title.text = "Stats"
	stats_title.add_theme_font_size_override("font_size", 14)
	stats_title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	stats_col.add_child(stats_title)

	_stats_label = Label.new()
	_stats_label.add_theme_font_size_override("font_size", 14)
	stats_col.add_child(_stats_label)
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


# ── Bag pane ─────────────────────────────────────────────────────────────────

func _build_bag_pane(main_row: BoxContainer) -> void:
	var pane: VBoxContainer = VBoxContainer.new()
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	pane.size_flags_stretch_ratio = 1.0
	pane.add_theme_constant_override("separation", 8)
	main_row.add_child(pane)

	_bag_header = Label.new()
	_bag_header.add_theme_font_size_override("font_size", 15)
	_bag_header.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	pane.add_child(_bag_header)

	_bag_grid = GridContainer.new()
	_bag_grid.columns = BAG_COLUMNS_PORTRAIT if _is_portrait else BAG_COLUMNS_LANDSCAPE
	_bag_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bag_grid.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	_bag_grid.add_theme_constant_override("h_separation", 6)
	_bag_grid.add_theme_constant_override("v_separation", 6)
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
	if item.item_type == ItemResource.ItemType.EQUIPMENT:
		if _inv_service.equip(_selected_hero_id, item):
			equipment_changed.emit(_selected_hero_id)
			_rebuild()
	elif item.item_type == ItemResource.ItemType.CONSUMABLE:
		if _is_combat:
			item_use_requested.emit(item)
			close()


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
	var frame_h: float = full.get_height() / float(PORTRAIT_SHEET_VFRAMES)
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = full
	atlas.region = Rect2(0, PORTRAIT_SHEET_FRONT_FRAME * frame_h, full.get_width(), frame_h)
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
		lines.append("%d AP · %s" % [item.ap_cost, ItemResource.EffectType.keys()[item.effect_type]])
	if item.description != "":
		lines.append(item.description)
	return "\n".join(lines)
