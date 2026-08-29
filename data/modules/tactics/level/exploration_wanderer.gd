class_name ExplorationWanderer
extends Node3D

enum Kind { MOB, NPC }

const WALK_SPEED: float = 2.2
const LEASH_RANGE: float = 3.15
const WAIT_MIN: float = 1.4
const WAIT_MAX: float = 3.8
const NEIGHBOR_HEIGHT: float = 0.51
const NPC_LABEL_COLOR := Color(1.0, 0.88, 0.35, 1.0)
const MOB_LABEL_COLOR := Color(0.95, 0.95, 0.95, 1.0)

var kind: Kind = Kind.MOB
var origin_tile: TacticsTile = null
var current_tile: TacticsTile = null
var roster: Array = []
var mob_id: String = ""
var npc_data: Dictionary = {}

var _dest_tile: TacticsTile = null
var _moving: bool = false
var _wait_left: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sprite: Sprite3D = null
var _label: Label3D = null


func setup_mob(tile: TacticsTile, sprite_path: String, mob_roster: Array, id: String = "") -> void:
	kind = Kind.MOB
	roster = mob_roster
	mob_id = id
	npc_data = {}
	_setup_common(tile, sprite_path)
	_setup_label()
	set_info_visible(false)


func setup_npc(tile: TacticsTile, sprite_path: String, data: Dictionary) -> void:
	kind = Kind.NPC
	npc_data = data
	roster = []
	_setup_common(tile, sprite_path)
	_setup_label()
	set_info_visible(true)


func is_on_tile(tile: TacticsTile) -> bool:
	return tile != null and (current_tile == tile or _dest_tile == tile)


func set_info_visible(visible_now: bool) -> void:
	if _label == null:
		return
	if kind == Kind.NPC:
		_label.visible = true
		return
	_label.visible = visible_now


func _setup_common(tile: TacticsTile, sprite_path: String) -> void:
	origin_tile = tile
	current_tile = tile
	global_position = tile.global_position
	_rng.randomize()
	_wait_left = _rng.randf_range(WAIT_MIN, WAIT_MAX)
	_sprite = Sprite3D.new()
	_sprite.name = "Sprite"
	if sprite_path != "" and ResourceLoader.exists(sprite_path):
		_sprite.texture = load(sprite_path)
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.shaded = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	var tex: Texture2D = _sprite.texture
	var cell: int = 128
	if tex and tex.get_height() >= 2:
		cell = tex.get_height() / 2
	_sprite.vframes = 2
	_sprite.hframes = 1
	if tex:
		_sprite.hframes = maxi(1, int(tex.get_width() / cell))
	_sprite.frame = 0
	_sprite.position = Vector3(0, 0.5, 0)
	add_child(_sprite)


func _setup_label() -> void:
	_label = Label3D.new()
	_label.name = "InfoLabel"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.shaded = false
	_label.double_sided = true
	_label.fixed_size = false
	_label.pixel_size = CombatFloatText._PIXEL_SIZE
	_label.font_size = CombatFloatText._FONT_SIZE
	_label.outline_size = CombatFloatText._OUTLINE_SIZE
	_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	_label.render_priority = 16
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label.position = Vector3(0, 1.45, 0)
	if kind == Kind.NPC:
		_label.modulate = NPC_LABEL_COLOR
		var npc_name: String = str(npc_data.get("name", "")).strip_edges()
		if npc_name == "":
			npc_name = str(npc_data.get("id", "NPC"))
		_label.text = npc_name
		_label.visible = true
	else:
		_label.modulate = MOB_LABEL_COLOR
		_label.text = _format_mob_roster()
		_label.visible = false
	add_child(_label)


func _format_mob_roster() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for entry: Variant in roster:
		var enemy_id: String = MobEncounterService.roster_entry_id(entry)
		if enemy_id == "":
			continue
		var level: int = MobEncounterService.roster_entry_level(entry, 1)
		var display: String = enemy_id
		var path: String = "res://data/models/world/stats/mob/%s.tres" % enemy_id
		if ResourceLoader.exists(path):
			var stats: StatsResource = load(path) as StatsResource
			if stats:
				display = stats.get_display_name()
		lines.append("%s  Lv %d" % [display, level])
	return "\n".join(lines)


func _process(delta: float) -> void:
	_update_sprite()
	if _is_stationary():
		return
	if _moving:
		return
	if _is_player_busy():
		return
	_wait_left -= delta
	if _wait_left > 0.0:
		return
	_try_step()


func _try_step() -> void:
	if not current_tile:
		_wait_left = WAIT_MIN
		return
	var candidates: Array[TacticsTile] = []
	for neighbor: Node3D in current_tile.get_neighbors(NEIGHBOR_HEIGHT):
		var tile: TacticsTile = neighbor as TacticsTile
		if tile and _can_enter(tile):
			candidates.append(tile)
	if candidates.is_empty():
		_wait_left = _rng.randf_range(WAIT_MIN, WAIT_MAX)
		return
	_start_walk(candidates[_rng.randi_range(0, candidates.size() - 1)])


func _can_enter(tile: TacticsTile) -> bool:
	if not _within_leash(tile):
		return false
	var leader_tile: TacticsTile = _get_leader_tile()
	if leader_tile and tile == leader_tile:
		return false
	var arena: ProceduralTacticsArena = _get_arena()
	if arena:
		for wanderer: ExplorationWanderer in arena.wanderers:
			if wanderer != self and wanderer.is_on_tile(tile):
				return false
	return true


func _within_leash(tile: TacticsTile) -> bool:
	if not origin_tile:
		return true
	var dx: float = tile.global_position.x - origin_tile.global_position.x
	var dz: float = tile.global_position.z - origin_tile.global_position.z
	return Vector2(dx, dz).length() <= LEASH_RANGE


func _start_walk(dest: TacticsTile) -> void:
	_dest_tile = dest
	_moving = true
	_face_direction(dest.global_position - global_position)
	var dist: float = global_position.distance_to(dest.global_position)
	var duration: float = maxf(dist / WALK_SPEED, 0.12)
	var tween: Tween = create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "global_position", dest.global_position, duration)
	tween.finished.connect(_on_arrived)


func _face_direction(dir: Vector3) -> void:
	var flattened: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if flattened.length_squared() < 0.0001:
		return
	var fixed_dir: Vector3 = flattened * (Vector3(1, 0, 0) if abs(flattened.x) > abs(flattened.z) else Vector3(0, 0, 1))
	var angle: float = Vector3.FORWARD.signed_angle_to(fixed_dir.normalized(), Vector3.UP) + PI
	rotation = Vector3.UP * angle


func _update_sprite() -> void:
	if not _sprite:
		return
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
	if not cam:
		return
	var camera_forward: Vector3 = -cam.global_basis.z
	var scalar: float = global_basis.z.dot(camera_forward)
	_sprite.flip_h = global_basis.x.dot(camera_forward) > 0
	if scalar < -0.306:
		_sprite.frame = 0
	elif scalar > 0.306:
		_sprite.frame = _sprite.hframes


func _on_arrived() -> void:
	if _dest_tile:
		current_tile = _dest_tile
	_dest_tile = null
	_moving = false
	_wait_left = _rng.randf_range(WAIT_MIN, WAIT_MAX)


func _is_stationary() -> bool:
	return kind == Kind.NPC and bool(npc_data.get("stationary", false))


func _get_arena() -> ProceduralTacticsArena:
	var node: Node = get_parent()
	while node:
		if node is ProceduralTacticsArena:
			return node as ProceduralTacticsArena
		node = node.get_parent()
	return null


func _get_leader_tile() -> TacticsTile:
	var node: Node = get_parent()
	while node:
		if node is ExplorationLevel:
			var level: ExplorationLevel = node as ExplorationLevel
			if level.leader:
				return level.leader.get_tile()
			return null
		node = node.get_parent()
	return null


func _is_player_busy() -> bool:
	var node: Node = get_parent()
	while node:
		if node is ExplorationLevel:
			var level: ExplorationLevel = node as ExplorationLevel
			if level.stage == ExplorationLevel.STAGE_MOVING:
				return true
			if level.hud != null and (level.hud.is_dialogue_open() or level.hud.is_battle_results_open()):
				return true
			return false
		node = node.get_parent()
	return false
