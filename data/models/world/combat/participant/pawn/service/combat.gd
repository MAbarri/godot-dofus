class_name TacticsPawnCombatService
extends RefCounted
## Service class for managing spell-cast actions of pawns in the tactics game

var _vfx: SpellVfxSequence = null


## Executes a spell cast from [param pawn] targeting [param target_pawn].
## Called every physics frame during STAGE_ATTACK until the animation resolves.
##
## @param pawn: The casting TacticsPawn
## @param target_pawn: The TacticsPawn receiving the spell effect
## @param spell: The [SpellResource] being cast
## @param delta: Time elapsed since the last frame
## @return: True once the cast animation has fully resolved
func cast_spell_on_pawn(pawn: TacticsPawn, target_pawn: TacticsPawn, spell: SpellResource, delta: float) -> bool:
	# Make the caster face the target (skip for self-casts)
	if target_pawn != pawn:
		pawn.serv.movement.look_at_direction(pawn, target_pawn.global_position - pawn.global_position)

	if spell.has_vfx():
		return _cast_with_vfx(pawn, target_pawn, spell, delta)

	# Apply the spell effect exactly once, once the wind-up portion of the animation has passed
	if not pawn.res.has_applied_spell_effect \
			and pawn.res.can_cast_spell(spell) \
			and pawn.res.wait_delay > TacticsPawnResource.MIN_TIME_FOR_ATTACK / 4.0:
		_apply_spell_effect(pawn, target_pawn, spell)
		pawn.res.spend_spell(spell)
		pawn.res.has_applied_spell_effect = true
	
	# Wait for the full animation to finish before declaring "done"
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
		_vfx.play(spell, pawn, target_pawn)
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


## Applies the spell's effect to [param target_pawn].
func _apply_spell_effect(caster: TacticsPawn, target: TacticsPawn, spell: SpellResource) -> void:
	match spell.effect_type:
		SpellResource.EffectType.DAMAGE:
			target.stats.apply_damage(spell.damage, target.res)
			CombatFloatText.show_damage(target, spell.damage)
			if spell.life_steal_amount > 0:
				var stolen: int = mini(spell.life_steal_amount, spell.damage)
				caster.stats.apply_to_curr_health(stolen)
				CombatFloatText.show_heal(caster, stolen)
			if DebugLog.debug_enabled:
				print_rich("[color=pink]%s cast '%s' on %s for %d dmg. AP left: %d[/color]" % [
					caster, spell.spell_name, target, spell.damage,
					caster.res.ap_current - spell.ap_cost])

		SpellResource.EffectType.HEAL:
			target.stats.apply_to_curr_health(spell.heal_amount)
			CombatFloatText.show_heal(target, spell.heal_amount)
			if DebugLog.debug_enabled:
				print_rich("[color=cyan]%s cast '%s' on %s, healed %d HP.[/color]" % [
					caster, spell.spell_name, target, spell.heal_amount])

		SpellResource.EffectType.SHIELD:
			target.res.shield_current += spell.shield_amount
			CombatFloatText.show_shield(target, spell.shield_amount)
			if DebugLog.debug_enabled:
				print_rich("[color=yellow]%s cast '%s' on %s, added %d shield.[/color]" % [
					caster, spell.spell_name, target, spell.shield_amount])
