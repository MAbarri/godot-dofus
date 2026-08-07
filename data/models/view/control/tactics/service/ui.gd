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
		ctrl.get_node("%ControllerHints").texture = ctrl.layout_xbox
	else:
		ctrl.get_node("%ControllerHints").texture = ctrl.layout_pc


## Drives HUD section content based on whether there is an actionable pawn.[br]
## The HUDBar is now always visible — this method no longer toggles bar visibility.
## Content (spell grid, character info, button states) is driven by controls.gd.
func set_actions_menu_visibility(v: bool, p: TacticsPawn, ctrl: TacticsControls) -> void:
	# HUDBar visibility is permanent — nothing to toggle here.
	# All per-section state is handled in TacticsControls.set_actions_menu_visibility().
	pass
