class_name TacticsPawnCombatService
extends RefCounted
## Service class for managing spell-cast actions of pawns in the tactics game

var _vfx: SpellVfxSequence = null


## Executes a spell cast from [param pawn] targeting [param target_pawn].
## Called every physics frame during STAGE_ATTACK until the animation resolves.
func cast_spell_on_pawn(pawn: TacticsPawn, target_pawn: TacticsPawn, spell: SpellResource, delta: float) -> bool:
	if target_pawn and target_pawn != pawn:
		pawn.serv.movement.look_at_direction(pawn, target_pawn.global_position - pawn.global_position)

	if spell.has_vfx():
		return _cast_with_vfx(pawn, target_pawn, spell, delta)

	if not pawn.res.has_applied_spell_effect \
			and pawn.res.can_cast_spell(spell) \
			and pawn.res.wait_delay > TacticsPawnResource.MIN_TIME_FOR_ATTACK / 4.0:
		_apply_spell_effect(pawn, target_pawn, spell)
		pawn.res.spend_spell(spell)
		pawn.res.has_applied_spell_effect = true

	if pawn.res.wait_delay < TacticsPawnResource.MIN_TIME_FOR_ATTACK:
		pawn.res.wait_delay += delta
		return false

	pawn.res.wait_delay = 0.0
	pawn.res.has_applied_spell_effect = false
	return true


func _cast_with_vfx(pawn: TacticsPawn, target_pawn: TacticsPawn, spell: SpellResource, delta: float) -> bool:
	if _vfx == null:
		_vfx = SpellVfxSequence.new()
		var host: Node = pawn
		while host and not (host is TacticsLevel):
			host = host.get_parent()
		if host == null:
			host = pawn
		host.add_child(_vfx)
		_vfx.play(spell, pawn, target_pawn if target_pawn else pawn)
	_vfx.advance(delta)
	if not pawn.res.has_applied_spell_effect \
			and pawn.res.can_cast_spell(spell) \
			and _vfx.consume_impact():
		_apply_spell_effect(pawn, target_pawn, spell)
		pawn.res.spend_spell(spell)
		pawn.res.has_applied_spell_effect = true
	if not _vfx.is_finished():
		return false
	if is_instance_valid(_vfx):
		_vfx.queue_free()
	_vfx = null
	pawn.res.has_applied_spell_effect = false
	return true


func _apply_spell_effect(caster: TacticsPawn, target: TacticsPawn, spell: SpellResource) -> void:
	var origin: TacticsTile = caster.res.spell_origin_tile
	SpellResolver.apply_cast(caster, origin, target, spell)
