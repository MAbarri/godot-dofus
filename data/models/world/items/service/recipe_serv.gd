class_name RecipeService
extends RefCounted

const RECIPES_PATH: String = "res://data/models/world/items/recipes.json"

var _recipes: Array = []


func load_recipes() -> void:
	_recipes = []
	if not FileAccess.file_exists(RECIPES_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RECIPES_PATH))
	if parsed is Array:
		_recipes = parsed


func all_recipes() -> Array:
	if _recipes.is_empty():
		load_recipes()
	return _recipes


func recipes_for_kind(kind: String) -> Array:
	var out: Array = []
	for entry: Variant in all_recipes():
		if not (entry is Dictionary):
			continue
		if str((entry as Dictionary).get("kind", "equipment")) == kind:
			out.append(entry)
	return out


func can_craft(inv: InventoryService, recipe: Dictionary, craft_level_max: int) -> bool:
	if int(recipe.get("craft_level", 1)) > craft_level_max:
		return false
	if inv.get_fils() < int(recipe.get("fils_cost", 0)):
		return false
	var result_path: String = str(recipe.get("result", ""))
	if result_path == "" or not ResourceLoader.exists(result_path):
		return false
	var result: ItemResource = load(result_path) as ItemResource
	if result == null:
		return false
	if not inv.has_room_for(result):
		return false
	var ingredients: Variant = recipe.get("ingredients", [])
	if not (ingredients is Array):
		return false
	for raw: Variant in ingredients:
		if not (raw is Dictionary):
			return false
		var path: String = str((raw as Dictionary).get("item", ""))
		var need: int = int((raw as Dictionary).get("qty", 1))
		if path == "" or not ResourceLoader.exists(path):
			return false
		var mat: ItemResource = load(path) as ItemResource
		if mat == null or inv.get_quantity(mat) < need:
			return false
	return true


func craft(inv: InventoryService, recipe: Dictionary, craft_level_max: int) -> bool:
	if not can_craft(inv, recipe, craft_level_max):
		return false
	var cost: int = int(recipe.get("fils_cost", 0))
	if not inv.spend_fils(cost):
		return false
	var ingredients: Array = recipe.get("ingredients", [])
	for raw: Variant in ingredients:
		var mat: ItemResource = load(str((raw as Dictionary).get("item", ""))) as ItemResource
		var need: int = int((raw as Dictionary).get("qty", 1))
		for _i: int in need:
			inv.consume(mat)
	var result: ItemResource = load(str(recipe.get("result", ""))) as ItemResource
	var qty: int = maxi(1, int(recipe.get("qty", 1)))
	return inv.add_item(result, qty)
