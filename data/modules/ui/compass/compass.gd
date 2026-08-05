extends Control
## Exploration-mode compass widget.
##
## Displays a small circular N/E/S/W indicator in the top-right corner.
## The inner [code]Dial[/code] Control rotates each frame to match the camera's
## horizontal pivot, so whichever cardinal direction is currently "into the screen"
## drifts toward the top of the widget as the player rotates the camera (Q/E).
##
## World-axis convention (from tile_raycasting.gd): North = -Z, East = +X.
## The camera's [code]t_pivot[/code] rotates around Y.  Assigning
## [code]dial.rotation_degrees = t_pivot.rotation_degrees.y[/code] each frame
## is sufficient: when y_rot = 0 the camera looks South (+Z), so North appears at
## the bottom; as the player presses E (y_rot += 90) the dial rotates clockwise,
## bringing North upward -- matching the intuition "N is where I came from / I'm
## now facing East".
##
## [param t_pivot] must be set by the parent scene before this node is visible.

## The camera's horizontal-rotation pivot.  Set by [code]main.gd[/code] once the
## TacticsCamera node is ready.
var t_pivot: Node3D = null

## The inner dial that rotates to reflect camera heading.
@onready var dial: Control = $Dial


func _process(_delta: float) -> void:
	if t_pivot:
		dial.rotation_degrees = t_pivot.rotation_degrees.y
