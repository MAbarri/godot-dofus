class_name EconomyService
extends RefCounted

const ITEMS_DIR: String = "res://data/models/world/items/"


static func is_sellable(item: ItemResource) -> bool:
	if item == null:
		return false
	if item.item_type == ItemResource.ItemType.QUEST:
		return false
	return item.sell_price > 0


static func vendor_matches(item: ItemResource, craft_kind: String, craft_level_max: int) -> bool:
	if item == null or item.buy_price <= 0:
		return false
	if item.min_level > craft_level_max:
		return false
	if craft_kind == "equipment":
		return item.item_type == ItemResource.ItemType.EQUIPMENT
	if craft_kind == "consumable":
		return item.item_type == ItemResource.ItemType.CONSUMABLE or item.item_type == ItemResource.ItemType.CRAFTING
	return false


static func list_vendor_stock(craft_kind: String, craft_level_max: int) -> Array[ItemResource]:
	var out: Array[ItemResource] = []
	_collect_dir(ITEMS_DIR, craft_kind, craft_level_max, out)
	out.sort_custom(func(a: ItemResource, b: ItemResource) -> bool:
		if a.min_level != b.min_level:
			return a.min_level < b.min_level
		return a.item_name < b.item_name
	)
	return out


static func buy(inv: InventoryService, item: ItemResource, qty: int = 1) -> bool:
	if item == null or qty <= 0 or item.buy_price <= 0:
		return false
	if item.item_type == ItemResource.ItemType.QUEST:
		return false
	var total: int = item.buy_price * qty
	if inv.get_fils() < total:
		return false
	if not inv.has_room_for(item):
		return false
	if not inv.spend_fils(total):
		return false
	return inv.add_item(item, qty)


static func sell(inv: InventoryService, item: ItemResource, qty: int = 1) -> bool:
	if not is_sellable(item) or qty <= 0:
		return false
	if inv.get_quantity(item) < qty:
		return false
	for _i: int in qty:
		inv.consume(item)
	inv.add_fils(item.sell_price * qty)
	return true


static func _collect_dir(dir_path: String, craft_kind: String, craft_level_max: int, out: Array[ItemResource]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		if dir.current_is_dir() and name != "." and name != "..":
			_collect_dir(dir_path.path_join(name), craft_kind, craft_level_max, out)
		elif name.ends_with(".tres"):
			var path: String = dir_path.path_join(name)
			var item: ItemResource = load(path) as ItemResource
			if vendor_matches(item, craft_kind, craft_level_max):
				out.append(item)
		name = dir.get_next()
	dir.list_dir_end()
