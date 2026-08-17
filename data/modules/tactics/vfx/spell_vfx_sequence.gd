class_name SpellVfxSequence
extends Node3D

const INSTANT_DELAY: float = 0.15
const TIMEOUT: float = 4.0

var impact_ready: bool = false

var _elapsed: float = 0.0
var _did_impact: bool = false
var _finished: bool = false
var _spell: SpellResource
var _caster: TacticsPawn
var _target: TacticsPawn
var _caster_fx: SpellFxSprite
var _impact_fx: SpellFxSprite
var _proj: SpellFxSprite
var _from: Vector3
var _to: Vector3
var _use_proj: bool = false


func play(spell: SpellResource, caster: TacticsPawn, target: TacticsPawn) -> void:
	_spell = spell
	_caster = caster
	_target = target
	if not spell.caster_vfx.is_empty():
		_caster_fx = _make_fx(spell.caster_vfx, false)
		if _caster_fx:
			_place(_caster_fx, caster)
	_use_proj = spell.vfx_delivery == SpellResource.VfxDelivery.PROJECTILE \
			and not spell.projectile_vfx.is_empty() and target != caster
	if _use_proj:
		_from = _anchor(caster)
		_to = _anchor(target)
		_proj = _make_fx(spell.projectile_vfx, true)
		if _proj:
			_proj.global_position = _from
			_aim(_proj, _from, _to)
		else:
			_use_proj = false


func advance(delta: float) -> void:
	if _finished:
		return
	_elapsed += delta
	if is_instance_valid(_caster_fx):
		_caster_fx.advance(delta)
		_place(_caster_fx, _caster)
	if is_instance_valid(_impact_fx):
		_impact_fx.advance(delta)
		_place(_impact_fx, _target)
	if _use_proj and is_instance_valid(_proj) and not _did_impact:
		_to = _anchor(_target)
		var dist: float = _from.distance_to(_to)
		var speed: float = maxf(_spell.projectile_speed, 0.1)
		var dur: float = dist / speed
		var k: float = 1.0 if dur <= 0.001 else clampf(_elapsed / dur, 0.0, 1.0)
		_proj.advance(delta)
		_proj.global_position = _from.lerp(_to, k)
		_aim(_proj, _from, _to)
		if k >= 1.0:
			_trigger_impact()
			_proj.queue_free()
			_proj = null
	elif not _use_proj and not _did_impact and _elapsed >= INSTANT_DELAY:
		_trigger_impact()
	if _elapsed >= TIMEOUT and not _did_impact:
		_trigger_impact()
	if _did_impact:
		var c_done: bool = _caster_fx == null or not is_instance_valid(_caster_fx) or _caster_fx.is_finished()
		var i_done: bool = _impact_fx == null or not is_instance_valid(_impact_fx) or _impact_fx.is_finished()
		var p_done: bool = not is_instance_valid(_proj)
		if c_done and i_done and p_done:
			_finished = true


func consume_impact() -> bool:
	if not impact_ready:
		return false
	impact_ready = false
	return true


func is_finished() -> bool:
	return _finished


func _trigger_impact() -> void:
	if _did_impact:
		return
	_did_impact = true
	if _spell and not _spell.impact_vfx.is_empty():
		_impact_fx = _make_fx(_spell.impact_vfx, false)
		if _impact_fx:
			_place(_impact_fx, _target)
			_aim(_impact_fx, _anchor(_caster), _anchor(_target))
	impact_ready = true


func _make_fx(path: String, looping: bool) -> SpellFxSprite:
	var fx := SpellFxSprite.new()
	if not fx.configure(path, looping):
		fx.free()
		return null
	add_child(fx)
	return fx


func _anchor(pawn: TacticsPawn) -> Vector3:
	if not is_instance_valid(pawn):
		return Vector3.ZERO
	if pawn.character:
		return pawn.character.global_position
	return pawn.global_position + Vector3(0.0, 0.6, 0.0)


func _place(fx: SpellFxSprite, pawn: TacticsPawn) -> void:
	if not is_instance_valid(fx) or not is_instance_valid(pawn):
		return
	var pos: Vector3 = _anchor(pawn)
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
	if cam:
		pos += -cam.global_basis.z * 0.08
	fx.global_position = pos


func _aim(fx: SpellFxSprite, from: Vector3, to: Vector3) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
		return
	fx.flip_h = (to - from).dot(cam.global_basis.x) < 0.0
