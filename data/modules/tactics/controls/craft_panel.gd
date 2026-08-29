class_name CraftPanel
extends PanelContainer

signal closed

const MARGIN_LANDSCAPE: float = 72.0
const MARGIN_PORTRAIT: float = 28.0
const TOP_MARGIN_LANDSCAPE: float = 20.0
const TOP_MARGIN_PORTRAIT: float = 200.0
const GAP_ABOVE_HUD: float = 20.0
const MAX_WIDTH: float = 720.0

var _inv: InventoryService = null
var _recipes: RecipeService = null
var _npc: Dictionary = {}
var _list: VBoxContainer = null
var _fils: Label = null
var _title: Label = null
var _status: Label = null


func _ready() -> void:
	_build()
	_reposition()
	get_tree().root.size_changed.connect(_reposition)


func open(inv: InventoryService, recipes: RecipeService, npc_data: Dictionary) -> void:
	_inv = inv
	_recipes = recipes
	_npc = npc_data
	if _title:
		_title.text = "Craft — %s" % str(npc_data.get("name", "Crafter"))
	_refresh()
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
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	col.add_child(head)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", TacticsControls.ui_font(18))
	_title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	head.add_child(_title)
	_fils = Label.new()
	_fils.add_theme_font_size_override("font_size", TacticsControls.ui_font(16))
	_fils.add_theme_color_override("font_color", Color(0.95, 0.86, 0.4))
	head.add_child(_fils)
	var close_btn: Button = Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = TacticsControls.ui_size(Vector2(88, 36))
	close_btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(14))
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", TacticsControls.ui_font(12))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_status)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)


func _reposition() -> void:
	var view_size: Vector2 = Vector2(TacticsControls.layout_size())
	var portrait: bool = view_size.y > view_size.x
	var bar_h: float = TacticsControls.hud_clearance(view_size.y)
	var top_m: float = TOP_MARGIN_PORTRAIT if portrait else TOP_MARGIN_LANDSCAPE
	var margin: float = MARGIN_PORTRAIT if portrait else MARGIN_LANDSCAPE
	var avail_h: float = maxf(1.0, view_size.y - bar_h - GAP_ABOVE_HUD - top_m)
	var card_w: float = minf(MAX_WIDTH, view_size.x - margin * 2.0)
	var card_h: float = avail_h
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


func _refresh() -> void:
	if _fils and _inv:
		_fils.text = "%d Fils" % _inv.get_fils()
	if _list == null:
		return
	for child: Node in _list.get_children():
		child.queue_free()
	if _inv == null or _recipes == null:
		return
	var cap: int = int(_npc.get("craft_level_max", 1))
	var kind: String = str(_npc.get("craft_kind", "equipment"))
	if _status:
		_status.text = "Crafts up to level %d" % cap
	var recipes: Array = _recipes.recipes_for_kind(kind)
	recipes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("craft_level", 1)) < int(b.get("craft_level", 1))
	)
	for entry: Variant in recipes:
		if entry is Dictionary:
			_list.add_child(_make_row(entry as Dictionary, cap))


func _make_row(recipe: Dictionary, cap: int) -> Control:
	var result_path: String = str(recipe.get("result", ""))
	var item: ItemResource = load(result_path) as ItemResource if ResourceLoader.exists(result_path) else null
	var need_lv: int = int(recipe.get("craft_level", 1))
	var locked: bool = need_lv > cap
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size = TacticsControls.ui_size(Vector2(0, 56))
	if item and item.icon != "" and ResourceLoader.exists(item.icon):
		row.add_child(_make_item_icon(item.icon, Vector2(52, 52)))
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_l: Label = Label.new()
	name_l.text = item.item_name if item else result_path.get_file()
	name_l.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	info.add_child(name_l)
	var mats_row: HBoxContainer = HBoxContainer.new()
	mats_row.add_theme_constant_override("separation", 4)
	var bits: PackedStringArray = PackedStringArray()
	var ingredients: Array = recipe.get("ingredients", [])
	for raw: Variant in ingredients:
		if not (raw is Dictionary):
			continue
		var path: String = str((raw as Dictionary).get("item", ""))
		var need: int = int((raw as Dictionary).get("qty", 1))
		var have: int = 0
		var mat_name: String = path.get_file().get_basename()
		if ResourceLoader.exists(path):
			var mat: ItemResource = load(path) as ItemResource
			if mat:
				mat_name = mat.item_name
				have = _inv.get_quantity(mat)
				if mat.icon != "" and ResourceLoader.exists(mat.icon):
					var mat_icon: TextureRect = _make_item_icon(mat.icon, Vector2(32, 32))
					mat_icon.tooltip_text = "%s %d/%d" % [mat_name, have, need]
					mats_row.add_child(mat_icon)
		bits.append("%s %d/%d" % [mat_name, have, need])
	if mats_row.get_child_count() > 0:
		info.add_child(mats_row)
	var cost: int = int(recipe.get("fils_cost", 0))
	bits.append("%d Fils" % cost)
	var sub: Label = Label.new()
	sub.text = " · ".join(bits)
	sub.add_theme_font_size_override("font_size", TacticsControls.ui_font(11))
	sub.add_theme_color_override("font_color", Color(0.7, 0.68, 0.6))
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(sub)
	row.add_child(info)
	var btn: Button = Button.new()
	btn.custom_minimum_size = TacticsControls.ui_size(Vector2(96, 36))
	btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(12))
	if locked:
		btn.text = "Lv %d" % need_lv
		btn.disabled = true
		btn.tooltip_text = "Need a better crafter (lv %d)" % need_lv
	else:
		btn.text = "Craft"
		btn.disabled = not _recipes.can_craft(_inv, recipe, cap)
		btn.pressed.connect(_on_craft.bind(recipe, cap))
	row.add_child(btn)
	return row


func _make_item_icon(icon_path: String, size: Vector2) -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.custom_minimum_size = TacticsControls.ui_size(size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = load(icon_path)
	return icon


func _on_craft(recipe: Dictionary, cap: int) -> void:
	if _recipes.craft(_inv, recipe, cap):
		_refresh()
