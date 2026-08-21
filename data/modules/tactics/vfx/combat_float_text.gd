class_name CombatFloatText
extends Label3D

const _DUR: float = 0.9
const _RISE: float = 0.85
const COLOR_DAMAGE: Color = Color(1.0, 0.35, 0.28)
const COLOR_HEAL: Color = Color(0.4, 0.95, 0.5)
const COLOR_SHIELD: Color = Color(0.5, 0.78, 1.0)

var _t: float = 0.0
var _origin: Vector3


static func show_damage(pawn: Node3D, amount: int) -> void:
	if amount <= 0:
		return
	_spawn(pawn, "-%d" % amount, COLOR_DAMAGE)


static func show_heal(pawn: Node3D, amount: int) -> void:
	if amount <= 0:
		return
	_spawn(pawn, "+%d" % amount, COLOR_HEAL)


static func show_shield(pawn: Node3D, amount: int) -> void:
	if amount <= 0:
		return
	_spawn(pawn, "+%d" % amount, COLOR_SHIELD)


static func _spawn(pawn: Node3D, label: String, color: Color) -> void:
	if pawn == null or not is_instance_valid(pawn):
		return
	var host: Node = _host(pawn)
	if host == null:
		return
	var n: CombatFloatText = CombatFloatText.new()
	host.add_child(n)
	n._configure(pawn.global_position + Vector3(0.0, 1.28, 0.0), label, color)


static func _host(pawn: Node) -> Node:
	var n: Node = pawn
	while n:
		if n is TacticsLevel:
			return n
		n = n.get_parent()
	if pawn.get_tree():
		return pawn.get_tree().root
	return null


func _configure(world_pos: Vector3, label: String, color: Color) -> void:
	text = label
	modulate = color
	outline_modulate = Color(0.05, 0.04, 0.03, 1.0)
	outline_size = 3
	font_size = 10
	fixed_size = true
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
