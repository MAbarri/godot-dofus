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
@onready var _north: Label = $Dial/North
@onready var _east: Label = $Dial/East
@onready var _south: Label = $Dial/South
@onready var _west: Label = $Dial/West
@onready var _pointer: Label = $Pointer

const BASE_SIZE: float = 90.0


func apply_size(size_px: float) -> void:
	if not is_node_ready():
		return
	var s: float = size_px / BASE_SIZE
	dial.pivot_offset = Vector2(size_px * 0.5, size_px * 0.5)
	_place(_north, 29.0, 4.0, 61.0, 26.0, s)
	_place(_east, 60.0, 34.0, 86.0, 56.0, s)
	_place(_south, 29.0, 62.0, 61.0, 84.0, s)
	_place(_west, 4.0, 34.0, 30.0, 56.0, s)
	_place(_pointer, 29.0, -4.0, 61.0, 14.0, s)
	_north.add_theme_font_size_override("font_size", int(round(16.0 * s)))
	_east.add_theme_font_size_override("font_size", int(round(13.0 * s)))
	_south.add_theme_font_size_override("font_size", int(round(13.0 * s)))
	_west.add_theme_font_size_override("font_size", int(round(13.0 * s)))
	_pointer.add_theme_font_size_override("font_size", int(round(11.0 * s)))


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse: InputEventMouseButton = event
	if mouse.button_index != MOUSE_BUTTON_LEFT or not mouse.pressed:
		return
	_rotate_camera()
	accept_event()


func _rotate_camera() -> void:
	TacticsCameraResource.y_rot += 90


func _place(node: Control, left: float, top: float, right: float, bottom: float, s: float) -> void:
	node.offset_left = left * s
	node.offset_top = top * s
	node.offset_right = right * s
	node.offset_bottom = bottom * s


func _process(_delta: float) -> void:
	if t_pivot:
		dial.rotation_degrees = t_pivot.rotation_degrees.y
