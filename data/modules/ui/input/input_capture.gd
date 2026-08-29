class_name InputCapture
extends Node3D

@export var res: InputCaptureResource = preload("res://data/models/view/control/input/capture/capture.tres")
var serv: InputCaptureService

var debug_ray_mesh: MeshInstance3D


func _ready() -> void:
	serv = InputCaptureService.new(res)
	set_process(DebugLog.visual_debug)
	set_physics_process(true)
	if DebugLog.visual_debug:
		debug_ray_mesh = serv.setup_debug_ray(self)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var ctrl: TacticsControls = get_parent() as TacticsControls
		if ctrl and ctrl.is_mouse_hovering_ui_elem():
			return
	serv.process_input(event)


func _physics_process(_delta: float) -> void:
	serv.sync_pointer_state()


func _process(_delta: float) -> void:
	if not DebugLog.visual_debug:
		set_process(false)
		return
	project_mouse_position(1, false)


func _unhandled_input(event: InputEvent) -> void:
	serv.handle_input(event)


func project_mouse_position(collision_mask: int, is_joystick: bool) -> Object:
	return serv.project_mouse_position(collision_mask, is_joystick, self)
