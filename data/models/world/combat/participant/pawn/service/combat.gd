class_name TacticsPawnCombatService
extends RefCounted
## Service class for managing spell-cast actions of pawns in the tactics game


## Executes a spell cast from [param pawn] targeting [param target_pawn].
## Called every physics frame during STAGE_ATTACK until the resolve window ends.
func cast_spell_on_pawn(pawn: TacticsPawn, target_pawn: TacticsPawn, spell: SpellResource, delta: float) -> bool:
	if target_pawn and target_pawn != pawn:
		pawn.serv.movement.look_at_direction(pawn, target_pawn.global_position - pawn.global_position)

	if not pawn.res.has_applied_spell_effect \
			and pawn.res.can_cast_spell(spell) \
			and pawn.res.wait_delay > TacticsPawnResource.attack_duration(pawn) / 4.0:
		_apply_spell_effect(pawn, target_pawn, spell)
		pawn.res.spend_spell(spell)
		pawn.res.has_applied_spell_effect = true

	if pawn.res.wait_delay < TacticsPawnResource.attack_duration(pawn):
		pawn.res.wait_delay += delta
		return false

	pawn.res.wait_delay = 0.0
	pawn.res.has_applied_spell_effect = false
	return true


func _apply_spell_effect(caster: TacticsPawn, target: TacticsPawn, spell: SpellResource) -> void:
	BattleJournal.add_used(caster.stats.get_display_name(), spell.spell_name)
	BattleJournal.add_ap(spell.ap_cost)
	var origin: TacticsTile = caster.res.spell_origin_tile
	SpellResolver.apply_cast(caster, origin, target, spell)
