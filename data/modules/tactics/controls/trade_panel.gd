class_name TradePanel
extends PanelContainer

signal closed

const MARGIN_LANDSCAPE: float = 72.0
const MARGIN_PORTRAIT: float = 28.0
const TOP_MARGIN_LANDSCAPE: float = 20.0
const TOP_MARGIN_PORTRAIT: float = 200.0
const GAP_ABOVE_HUD: float = 20.0
const MAX_WIDTH: float = 720.0

var _inv: InventoryService = null
var _npc: Dictionary = {}
var _buy_list: VBoxContainer = null
var _sell_list: VBoxContainer = null
var _fils: Label = null
var _title: Label = null


func _ready() -> void:
	_build()
	_reposition()
	get_tree().root.size_changed.connect(_reposition)


func open(inv: InventoryService, npc_data: Dictionary) -> void:
	_inv = inv
	_npc = npc_data
	if _title:
		_title.text = "Trade — %s" % str(npc_data.get("name", "Trader"))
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
	var columns: HBoxContainer = HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	col.add_child(columns)
	columns.add_child(_make_column("Buy", true))
	columns.add_child(_make_column("Sell", false))


func _make_column(caption: String, is_buy: bool) -> Control:
	var pane: VBoxContainer = VBoxContainer.new()
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var lab: Label = Label.new()
	lab.text = caption
	lab.add_theme_font_size_override("font_size", TacticsControls.ui_font(13))
	lab.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	pane.add_child(lab)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pane.add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	if is_buy:
		_buy_list = list
	else:
		_sell_list = list
	return pane


func _reposition() -> void:
	var view_size: Vector2 = Vector2(TacticsControls.layout_size())
	var portrait: bool = view_size.y > view_size.x
	var bar_h: float = TacticsControls.hud_clearance(view_size.y)
	var top_m: float = TOP_MARGIN_PORTRAIT if portrait else TOP_MARGIN_LANDSCAPE
	var margin: float = MARGIN_PORTRAIT if portrait else MARGIN_LANDSCAPE
	var avail_h: float = maxf(1.0, view_size.y - bar_h - GAP_ABOVE_HUD - top_m)
	var card_w: float = minf(MAX_WIDTH, view_size.x - margin * 2.0)
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	anchor_bottom = 0.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_END
	offset_left = -card_w * 0.5
	offset_right = card_w * 0.5
	offset_top = top_m
	offset_bottom = top_m + avail_h


func _refresh() -> void:
	if _fils and _inv:
		_fils.text = "%d Fils" % _inv.get_fils()
	_fill_buy()
	_fill_sell()


func _fill_buy() -> void:
	if _buy_list == null or _inv == null:
		return
	for child: Node in _buy_list.get_children():
		child.queue_free()
	var kind: String = str(_npc.get("craft_kind", "equipment"))
	var cap: int = int(_npc.get("craft_level_max", 1))
	for item: ItemResource in EconomyService.list_vendor_stock(kind, cap):
		_buy_list.add_child(_make_item_row(item, true))


func _fill_sell() -> void:
	if _sell_list == null or _inv == null:
		return
	for child: Node in _sell_list.get_children():
		child.queue_free()
	for item: ItemResource in _inv.get_bag_items():
		if EconomyService.is_sellable(item):
			_sell_list.add_child(_make_item_row(item, false))


func _make_item_row(item: ItemResource, is_buy: bool) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size = TacticsControls.ui_size(Vector2(0, 56))
	if item.icon != "" and ResourceLoader.exists(item.icon):
		row.add_child(_make_item_icon(item.icon, Vector2(52, 52)))
	var lab: Label = Label.new()
	var qty: int = _inv.get_quantity(item)
	var price: int = item.buy_price if is_buy else item.sell_price
	lab.text = "%s%s  %d Fils" % [item.item_name, (" ×%d" % qty) if (not is_buy and qty > 1) else "", price]
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lab.add_theme_font_size_override("font_size", TacticsControls.ui_font(12))
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(lab)
	var btn: Button = Button.new()
	btn.text = "Buy" if is_buy else "Sell"
	btn.custom_minimum_size = TacticsControls.ui_size(Vector2(64, 40))
	btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(12))
	if is_buy:
		btn.disabled = _inv.get_fils() < item.buy_price or not _inv.has_room_for(item)
		btn.pressed.connect(_on_buy.bind(item))
	else:
		btn.pressed.connect(_on_sell.bind(item))
	row.add_child(btn)
	return row


func _make_item_icon(icon_path: String, size: Vector2) -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.custom_minimum_size = TacticsControls.ui_size(size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = load(icon_path)
	return icon


func _on_buy(item: ItemResource) -> void:
	if EconomyService.buy(_inv, item, 1):
		_refresh()


func _on_sell(item: ItemResource) -> void:
	if EconomyService.sell(_inv, item, 1):
		_refresh()
