class_name CombatFloatText
extends Label3D

const _DUR: float = 0.9
const _RISE: float = 0.85
const _FONT_SIZE: int = 144
const _OUTLINE_SIZE: int = 24
const _PIXEL_SIZE: float = 0.0026
const COLOR_OUTLINE: Color = Color(0.82, 0.08, 0.08, 1.0)
const COLOR_PHYSICAL: Color = Color(0.92, 0.9, 0.88)
const COLOR_EARTH: Color = Color(0.62, 0.36, 0.16)
const COLOR_FIRE: Color = Color(1.0, 0.52, 0.12)
const COLOR_WATER: Color = Color(0.22, 0.55, 1.0)
const COLOR_AIR: Color = Color(0.32, 0.88, 0.38)
const COLOR_HEAL: Color = Color(0.4, 0.95, 0.5)
const COLOR_SHIELD: Color = Color(0.5, 0.78, 1.0)
const COLOR_BUFF: Color = Color(0.98, 0.84, 0.28)
const COLOR_DEBUFF: Color = Color(0.62, 0.42, 1.0)
const COLOR_UTILITY: Color = Color(0.92, 0.9, 0.78)
const COLOR_POISON: Color = Color(0.55, 0.88, 0.22)
const COLOR_OUTLINE_SOFT: Color = Color(0.05, 0.04, 0.03, 1.0)

var _t: float = 0.0
var _origin: Vector3


static func show_damage(
		pawn: Node3D,
		amount: int,
		crit: bool = false,
		damage_type: SpellResource.DamageType = SpellResource.DamageType.PHYSICAL
	) -> void:
	if amount <= 0:
		return
	var color: Color = _color_for_damage_type(damage_type)
	if crit:
		_spawn(pawn, "CRIT -%d" % amount, color, COLOR_OUTLINE, TacticsPawnSprite.HitKind.DAMAGE)
	else:
		_spawn(pawn, "-%d" % amount, color, COLOR_OUTLINE, TacticsPawnSprite.HitKind.DAMAGE)


static func show_heal(pawn: Node3D, amount: int) -> void:
	if amount <= 0:
		return
	_spawn(pawn, "+%d" % amount, COLOR_HEAL, COLOR_OUTLINE_SOFT, TacticsPawnSprite.HitKind.HEAL)


static func show_shield(pawn: Node3D, amount: int) -> void:
	if amount <= 0:
		return
	_spawn(pawn, "+%d" % amount, COLOR_SHIELD, COLOR_OUTLINE_SOFT, TacticsPawnSprite.HitKind.SHIELD)


static func show_status(pawn: Node3D, label: String, color: Color) -> void:
	if label == "":
		return
	_spawn(pawn, label, color, COLOR_OUTLINE_SOFT, TacticsPawnSprite.HitKind.NONE)


static func _color_for_damage_type(damage_type: SpellResource.DamageType) -> Color:
	match damage_type:
		SpellResource.DamageType.EARTH:
			return COLOR_EARTH
		SpellResource.DamageType.FIRE:
			return COLOR_FIRE
		SpellResource.DamageType.WATER:
			return COLOR_WATER
		SpellResource.DamageType.AIR:
			return COLOR_AIR
		_:
			return COLOR_PHYSICAL


static func _spawn(
		pawn: Node3D,
		label: String,
		color: Color,
		outline: Color,
		hit_kind: TacticsPawnSprite.HitKind
	) -> void:
	if pawn == null or not is_instance_valid(pawn):
		return
	if hit_kind != TacticsPawnSprite.HitKind.NONE:
		_play_hit_react(pawn, hit_kind)
	var host: Node = _host(pawn)
	if host == null:
		return
	var n: CombatFloatText = CombatFloatText.new()
	host.add_child(n)
	var stack: float = 0.0
	for child: Node in host.get_children():
		if child is CombatFloatText and child != n:
			stack += 0.34
	n._configure(pawn.global_position + Vector3(0.0, 1.28 + stack, 0.0), label, color, outline)


static func _play_hit_react(pawn: Node3D, hit_kind: TacticsPawnSprite.HitKind) -> void:
	if not (pawn is TacticsPawn):
		return
	var body: TacticsPawnSprite = (pawn as TacticsPawn).character
	if body:
		body.play_hit(hit_kind)


static func _host(pawn: Node) -> Node:
	var n: Node = pawn
	while n:
		if n is TacticsLevel:
			return n
		n = n.get_parent()
	if pawn.get_tree():
		return pawn.get_tree().root
	return null


func _configure(world_pos: Vector3, label: String, color: Color, outline: Color) -> void:
	text = label
	modulate = color
	outline_modulate = outline
	outline_size = _OUTLINE_SIZE
	font_size = _FONT_SIZE
	pixel_size = _PIXEL_SIZE
	fixed_size = false
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	shaded = false
	double_sided = true
	render_priority = 16
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	global_position = world_pos
	_origin = world_pos


func _process(delta: float) -> void:
	_t += delta
	var k: float = clampf(_t / _DUR, 0.0, 1.0)
	global_position = _origin + Vector3(0.0, _RISE * k, 0.0)
	var fade: float = 1.0 - k * k
	modulate.a = fade
	outline_modulate.a = fade
	if k >= 1.0:
		queue_free()
