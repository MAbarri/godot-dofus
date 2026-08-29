class_name MobEncounterService
extends RefCounted

const MAX_TEAMS: int = 4
const RESPAWN_DELAY: float = 0.5
const SIZE_WEIGHTS: Array[Vector2i] = [
	Vector2i(1, 2),
	Vector2i(2, 3),
	Vector2i(3, 22),
	Vector2i(4, 25),
	Vector2i(5, 22),
	Vector2i(6, 14),
	Vector2i(7, 10),
	Vector2i(8, 2),
]

const REGION_POOLS: Dictionary = {
	Vector2i(-2, 0): ["bonely", "skelington", "rattleman", "femur_ferguson", "the_unfinished"],
	Vector2i(-2, 1): ["bonely", "skelington", "rattleman", "femur_ferguson", "the_unfinished"],
	Vector2i(-2, 2): ["bonely", "skelington", "rattleman", "femur_ferguson", "the_unfinished"],
	Vector2i(-1, 1): ["pocketus_maximus", "sir_robbin", "the_tax_collector", "two_blade_trevor", "greg_the_professional"],
	Vector2i(-1, 2): ["pocketus_maximus", "sir_robbin", "the_tax_collector", "two_blade_trevor", "greg_the_professional"],
	Vector2i(0, 1): ["pocketus_maximus", "sir_robbin", "the_tax_collector", "two_blade_trevor", "greg_the_professional"],
	Vector2i(0, 2): ["pocketus_maximus", "sir_robbin", "the_tax_collector", "two_blade_trevor", "greg_the_professional"],
	Vector2i(1, 2): ["rage_rooster", "battle_cow", "the_sheepish_assassin", "murderous_goose", "war_pig"],
	Vector2i(2, 2): ["rage_rooster", "battle_cow", "the_sheepish_assassin", "murderous_goose", "war_pig"],
	Vector2i(-2, -2): ["rocky_balboa", "pebble", "boulder_dash", "granite_gobbler", "the_rock_bottom"],
	Vector2i(-2, -1): ["rocky_balboa", "pebble", "boulder_dash", "granite_gobbler", "the_rock_bottom"],
	Vector2i(-1, -2): ["rocky_balboa", "pebble", "boulder_dash", "granite_gobbler", "the_rock_bottom"],
	Vector2i(-1, -1): ["rocky_balboa", "pebble", "boulder_dash", "granite_gobbler", "the_rock_bottom"],
	Vector2i(0, -2): ["flexfin", "bass_armstrong", "tuna_turner", "squat_salmon", "the_codfather"],
	Vector2i(0, -1): ["flexfin", "bass_armstrong", "tuna_turner", "squat_salmon", "the_codfather"],
	Vector2i(1, -2): ["stump_fury", "branch_manager", "logan", "timber_rage", "the_lumber_grudge"],
	Vector2i(1, -1): ["stump_fury", "branch_manager", "logan", "timber_rage", "the_lumber_grudge"],
	Vector2i(2, -2): ["bob_the_builders_cousin", "hard_hat_harry", "foreman_baldric", "concrete_carl", "the_union_boss"],
	Vector2i(2, -1): ["bob_the_builders_cousin", "hard_hat_harry", "foreman_baldric", "concrete_carl", "the_union_boss"],
}

var _maps: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func has_pool(coords: Vector2i) -> bool:
	return REGION_POOLS.has(coords)


func clear() -> void:
	_maps.clear()


func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for key: String in _maps.keys():
		var slots: Array = _maps[key]
		var packed: Array = []
		for slot: Dictionary in slots:
			packed.append({
				"id": str(slot.get("id", "")),
				"row": int(slot.get("row", 0)),
				"col": int(slot.get("col", 0)),
				"roster": (slot.get("roster", []) as Array).duplicate(),
				"respawn_at": float(slot.get("respawn_at", -1.0)),
			})
		out[key] = packed
	return out


func apply_dict(data: Dictionary) -> void:
	_maps.clear()
	for key: Variant in data.keys():
		var raw: Variant = data[key]
		if not (raw is Array):
			continue
		var slots: Array = []
		for entry: Variant in raw:
			if not (entry is Dictionary):
				continue
			var coords: Vector2i = _coords_from_key(str(key))
			slots.append({
				"id": str(entry.get("id", "")),
				"row": int(entry.get("row", 0)),
				"col": int(entry.get("col", 0)),
				"roster": _normalize_roster(entry.get("roster", []), coords),
				"respawn_at": float(entry.get("respawn_at", -1.0)),
			})
		_maps[str(key)] = slots


func get_active_mobs(coords: Vector2i, map_data: Dictionary, world_time: float) -> Array:
	if not has_pool(coords):
		var authored: Variant = map_data.get("mobs", [])
		return authored if authored is Array else []
	var key: String = _map_key(coords)
	_ensure_slots(coords, map_data, world_time)
	var active: Array = []
	for slot: Dictionary in _maps[key]:
		_refresh_slot(slot, coords, world_time)
		if float(slot.get("respawn_at", -1.0)) >= 0.0:
			continue
		active.append({
			"id": str(slot.get("id", "")),
			"row": int(slot.get("row", 0)),
			"col": int(slot.get("col", 0)),
			"roster": (slot.get("roster", []) as Array).duplicate(),
		})
	return active


func mark_defeated(coords: Vector2i, mob_id: String, world_time: float) -> void:
	var key: String = _map_key(coords)
	if not _maps.has(key):
		return
	for slot: Dictionary in _maps[key]:
		if str(slot.get("id", "")) != mob_id:
			continue
		slot["respawn_at"] = world_time + RESPAWN_DELAY
		return


func get_slot_cell(coords: Vector2i, mob_id: String) -> Vector2i:
	var key: String = _map_key(coords)
	if not _maps.has(key):
		return Vector2i(-1, -1)
	for slot: Dictionary in _maps[key]:
		if str(slot.get("id", "")) == mob_id:
			return Vector2i(int(slot.get("row", -1)), int(slot.get("col", -1)))
	return Vector2i(-1, -1)


func _ensure_slots(coords: Vector2i, map_data: Dictionary, world_time: float) -> void:
	var key: String = _map_key(coords)
	if _maps.has(key):
		return
	var authored: Variant = map_data.get("mobs", [])
	var slots: Array = []
	if authored is Array:
		for entry: Variant in authored:
			if slots.size() >= MAX_TEAMS:
				break
			if not (entry is Dictionary):
				continue
			var slot: Dictionary = {
				"id": str(entry.get("id", "mob_%d_%d" % [int(entry.get("row", 0)), int(entry.get("col", 0))])),
				"row": int(entry.get("row", 0)),
				"col": int(entry.get("col", 0)),
				"roster": [],
				"respawn_at": -1.0,
			}
			slot["roster"] = _roll_roster(coords)
			slots.append(slot)
	_maps[key] = slots


func _refresh_slot(slot: Dictionary, coords: Vector2i, world_time: float) -> void:
	var respawn_at: float = float(slot.get("respawn_at", -1.0))
	if respawn_at < 0.0:
		var roster: Array = slot.get("roster", []) as Array
		if roster.is_empty():
			slot["roster"] = _roll_roster(coords)
		elif not (roster[0] is Dictionary and int((roster[0] as Dictionary).get("level", 0)) >= 1):
			slot["roster"] = _normalize_roster(roster, coords)
		return
	if world_time < respawn_at:
		return
	slot["respawn_at"] = -1.0
	slot["roster"] = _roll_roster(coords)


func _roll_roster(coords: Vector2i) -> Array:
	var pool: Array = REGION_POOLS.get(coords, [])
	if pool.is_empty():
		return []
	var level_range: Vector2i = ExplorationMapLayouts.get_level_range(coords)
	var size: int = _roll_team_size()
	var roster: Array = []
	for _i: int in size:
		var enemy_id: String = str(pool[_rng.randi_range(0, pool.size() - 1)])
		roster.append({
			"id": enemy_id,
			"level": MobLevel.roll_level(level_range.x, level_range.y),
		})
	return roster


func _normalize_roster(raw: Variant, coords: Vector2i) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	var level_range: Vector2i = ExplorationMapLayouts.get_level_range(coords)
	for entry: Variant in raw:
		if entry is Dictionary:
			var enemy_id: String = str(entry.get("id", "")).strip_edges()
			if enemy_id == "":
				continue
			var level: int = int(entry.get("level", 0))
			if level < 1:
				level = MobLevel.roll_level(level_range.x, level_range.y)
			out.append({"id": enemy_id, "level": level})
		else:
			var enemy_id2: String = str(entry).strip_edges()
			if enemy_id2 == "":
				continue
			out.append({
				"id": enemy_id2,
				"level": MobLevel.roll_level(level_range.x, level_range.y),
			})
	return out


func _roll_team_size() -> int:
	var total: int = 0
	for pair: Vector2i in SIZE_WEIGHTS:
		total += pair.y
	var roll: int = _rng.randi_range(1, total)
	var acc: int = 0
	for pair: Vector2i in SIZE_WEIGHTS:
		acc += pair.y
		if roll <= acc:
			return pair.x
	return 4


func _map_key(coords: Vector2i) -> String:
	return "%d_%d" % [coords.x, coords.y]


func _coords_from_key(key: String) -> Vector2i:
	var parts: PackedStringArray = key.split("_")
	if parts.size() < 2:
		return Vector2i.ZERO
	return Vector2i(int(parts[0]), int(parts[1]))


static func roster_entry_id(entry: Variant) -> String:
	if entry is Dictionary:
		return str(entry.get("id", "")).strip_edges()
	return str(entry).strip_edges()


static func roster_entry_level(entry: Variant, fallback: int = 1) -> int:
	if entry is Dictionary:
		return maxi(1, int(entry.get("level", fallback)))
	return maxi(1, fallback)
