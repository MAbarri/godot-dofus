class_name TacticsUIService
extends RefCounted
## Service class for managing UI-related functionalities in the Tactics game.

## Reference to the TacticsControlsResource.
var controls: TacticsControlsResource


## Initializes the TacticsUIService with the necessary controls resource.
func _init(_controls: TacticsControlsResource) -> void:
	controls = _controls


## Updates the controller hints based on the current input device.
func update_controller_hints(ctrl: TacticsControls) -> void:
	if controls.is_joystick:
		ctrl.get_node("%ControllerHints").texture = ctrl.layout_xbox # Set Xbox layout if using joystick
	else:
		ctrl.get_node("%ControllerHints").texture = ctrl.layout_pc # Set PC layout otherwise


## Sets the visibility of the actions menu and updates action button states.
func set_actions_menu_visibility(v: bool, p: TacticsPawn, ctrl: TacticsControls) -> void:
	if not ctrl.get_node("Actions").visible:
		ctrl.get_node("Actions/Attack").grab_focus() # Focus on Attack when menu first opens
	
	# Show menu only when the pawn can still act (turn not yet manually ended, alive)
	ctrl.get_node("Actions").visible = v and p.can_act()
	
	if not p:
		return
	
	# Attack is disabled when the pawn doesn't have enough AP for another attack
	ctrl.get_node("Actions/Attack").disabled = not p.can_pawn_attack()
