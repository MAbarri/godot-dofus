class_name TacticsPawnHudService
extends RefCounted
## Service class for managing the HUD (Heads-Up Display) of a pawn in the tactics game.
## Health/AP/MP/Shield are now shown in the screen-anchored StatsPanel (bottom-left).
## This service only handles the pawn-sprite tinting for unable-to-act state.


## Applies a tint to the pawn's sprite when it's unable to act
##
## @param pawn: The TacticsPawn to apply the tint to
func tint_when_unable_to_act(pawn: TacticsPawn) -> void:
	var _char_node: TacticsPawnSprite = pawn.get_node("Character")
	_char_node.modulate = Color(0.5, 0.5, 0.5) if not pawn.can_act() else Color(1, 1, 1)
