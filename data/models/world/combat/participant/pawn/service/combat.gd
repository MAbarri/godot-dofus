class_name TacticsPawnCombatService
extends RefCounted
## Service class for managing combat actions of pawns in the tactics game


## Executes an attack from one pawn to another
##
## @param pawn: The attacking TacticsPawn
## @param target_pawn: The TacticsPawn being attacked
## @param delta: Time elapsed since the last frame
## @return: Whether the attack was completed
func attack_target_pawn(pawn: TacticsPawn, target_pawn: TacticsPawn, delta: float) -> bool:
	# Make the attacking pawn face the target
	pawn.serv.movement.look_at_direction(pawn, target_pawn.global_position - pawn.global_position)
	
	# Once the attack animation wind-up has passed, apply damage and spend AP
	if pawn.can_pawn_attack() and pawn.res.wait_delay > TacticsPawnResource.MIN_TIME_FOR_ATTACK / 4.0:
		target_pawn.stats.apply_to_curr_health(-pawn.stats.attack_power)
		
		if DebugLog.debug_enabled:
			print_rich("[color=pink]Attacked ", target_pawn, " for ", pawn.stats.attack_power,
					" damage. AP remaining: ", pawn.res.ap_current - TacticsPawnResource.ATTACK_AP_COST, "[/color]")
		
		# Spend AP (emits pawn_attacked signal internally)
		pawn.res.spend_attack_ap()
	
	# Let the remaining animation finish before returning "done"
	if pawn.res.wait_delay < TacticsPawnResource.MIN_TIME_FOR_ATTACK:
		pawn.res.wait_delay += delta
		return false
	
	pawn.res.wait_delay = 0.0
	return true
