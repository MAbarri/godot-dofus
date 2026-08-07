class_name InventoryPanel
extends PanelContainer
## Popup overlay panel showing the party's equipped items and consumable bag.
##
## Opened/closed by the "Inventory" button in the Actions section of the HUDBar.
## Populated by [InventoryService] at open time.  Read-only in combat — equip/unequip
## is an exploration-mode operation.
##
## The panel is parented directly under [TacticsControls] (fullscreen overlay anchor).
## It is intentionally built programmatically to keep the .tscn clean.

## Emitted when the panel requests the player to use a consumable item.
## [param item]     The [ItemResource] to use.
signal item_use_requested(item: ItemResource)

var _inv_service: InventoryService = null
var _is_combat: bool = false

## Set up references.  Call once after the node is ready.
func setup(inv_service: InventoryService, is_combat: bool) -> void:
	_inv_service = inv_service
	_is_combat = is_combat


## Shows the panel and rebuilds its contents from the current inventory state.
func open(inv_service: InventoryService, is_combat: bool) -> void:
	_inv_service = inv_service
	_is_combat = is_combat
	_rebuild()
	visible = true


## Hides the panel.
func close() -> void:
	visible = false


# ── Internal ────────────────────────────────────────────────────────────────

func _rebuild() -> void:
	# Clear previous contents
	for child: Node in get_children():
		child.queue_free()
	
	var root: VBoxContainer = VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	
	# ── Header ──
	var header: HBoxContainer = HBoxContainer.new()
	root.add_child(header)
	
	var title: Label = Label.new()
	title.text = "Inventory"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	header.add_child(title)
	
	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.pressed.connect(close)
	header.add_child(close_btn)
	
	if _inv_service == null:
		var err: Label = Label.new()
		err.text = "No inventory loaded."
		root.add_child(err)
		return
	
	# ── Equipment section ──
	var equip_label: Label = Label.new()
	equip_label.text = "── Equipment ──"
	equip_label.add_theme_font_size_override("font_size", 14)
	equip_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	root.add_child(equip_label)
	
	if _inv_service.inventory.equipment.is_empty():
		var none_label: Label = Label.new()
		none_label.text = "(no items equipped)"
		none_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
		root.add_child(none_label)
	else:
		for hero_id: String in _inv_service.inventory.equipment.keys():
			var hero_row: Label = Label.new()
			hero_row.text = hero_id.capitalize() + ":"
			hero_row.add_theme_font_size_override("font_size", 13)
			root.add_child(hero_row)
			
			var hero_equip: Dictionary = _inv_service.inventory.equipment[hero_id]
			for slot: int in hero_equip.keys():
				var item: ItemResource = hero_equip[slot] as ItemResource
				if not item:
					continue
				var slot_name: String = ItemResource.EquipSlot.keys()[slot]
				var item_row: HBoxContainer = HBoxContainer.new()
				root.add_child(item_row)
				
				var slot_lbl: Label = Label.new()
				slot_lbl.text = "  [%s]" % slot_name
				slot_lbl.custom_minimum_size = Vector2(90, 0)
				slot_lbl.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
				item_row.add_child(slot_lbl)
				
				var name_lbl: Label = Label.new()
				name_lbl.text = item.item_name
				name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				item_row.add_child(name_lbl)
				
				# Show stat modifier summary
				if not item.stat_modifiers.is_empty():
					var mods: Array = []
					for k: String in item.stat_modifiers.keys():
						mods.append("+%s %s" % [item.stat_modifiers[k], k])
					var mod_lbl: Label = Label.new()
					mod_lbl.text = "  " + ", ".join(mods)
					mod_lbl.add_theme_color_override("font_color", Color(0.5, 0.9, 0.5))
					item_row.add_child(mod_lbl)
				
				if item.granted_spell:
					var spell_lbl: Label = Label.new()
					spell_lbl.text = "  ✦ " + item.granted_spell.spell_name
					spell_lbl.add_theme_color_override("font_color", Color(0.8, 0.5, 1.0))
					item_row.add_child(spell_lbl)
	
	# ── Party Bag section ──
	var bag_label: Label = Label.new()
	bag_label.text = "── Party Bag ──"
	bag_label.add_theme_font_size_override("font_size", 14)
	bag_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	root.add_child(bag_label)
	
	var consumables: Array[ItemResource] = _inv_service.get_available_consumables()
	if consumables.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "(party bag is empty)"
		empty_lbl.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
		root.add_child(empty_lbl)
	else:
		for item: ItemResource in consumables:
			var qty: int = _inv_service.get_quantity(item)
			var row: HBoxContainer = HBoxContainer.new()
			root.add_child(row)
			
			var name_lbl: Label = Label.new()
			name_lbl.text = item.item_name
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name_lbl)
			
			var qty_lbl: Label = Label.new()
			qty_lbl.text = "×%d" % qty
			qty_lbl.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
			qty_lbl.custom_minimum_size = Vector2(30, 0)
			row.add_child(qty_lbl)
			
			# In combat: "Use" button fires item_use_requested signal
			if _is_combat:
				var use_btn: Button = Button.new()
				use_btn.text = "Use (%d AP)" % item.ap_cost
				use_btn.disabled = qty <= 0
				use_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				use_btn.pressed.connect(_on_use_item.bind(item))
				row.add_child(use_btn)
			else:
				var ap_lbl: Label = Label.new()
				ap_lbl.text = "  %d AP" % item.ap_cost
				ap_lbl.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
				row.add_child(ap_lbl)


func _on_use_item(item: ItemResource) -> void:
	item_use_requested.emit(item)
	close()
