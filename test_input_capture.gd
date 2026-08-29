extends SceneTree


func _initialize() -> void:
	var ok := true
	var capture_res: InputCaptureResource = load("res://data/models/view/control/input/capture/capture.tres")
	var serv := InputCaptureService.new(capture_res)

	_reset_pointer_flags()
	var magnify := InputEventMagnifyGesture.new()
	magnify.factor = 1.05
	serv.process_input(magnify)
	if not TacticsCameraResource.is_pinching:
		printerr("FAIL magnify should set is_pinching")
		ok = false
	else:
		print("OK  magnify sets is_pinching")

	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	serv.process_input(press)
	if TacticsCameraResource.is_pinching or not TacticsCameraResource.lmb_held or TacticsCameraResource.drag_just_ended:
		printerr("FAIL click after magnify should clear pinch and start LMB")
		ok = false
	else:
		print("OK  click after magnify clears pinch")

	_reset_pointer_flags()
	serv = InputCaptureService.new(capture_res)
	serv.process_input(magnify)
	OS.delay_msec(InputCaptureService.MAGNIFY_HOLD_MS + 50)
	serv.sync_pointer_state()
	if TacticsCameraResource.is_pinching:
		printerr("FAIL magnify pinch should expire after hold")
		ok = false
	else:
		print("OK  magnify pinch expires")

	_reset_pointer_flags()
	serv = InputCaptureService.new(capture_res)
	serv.process_input(_touch(0, true, Vector2(10, 10)))
	serv.process_input(_touch(1, true, Vector2(40, 10)))
	if not TacticsCameraResource.is_pinching:
		printerr("FAIL two-finger should pinch")
		ok = false
	else:
		print("OK  two-finger pinch")
	serv.process_input(_touch(0, false, Vector2(10, 10)))
	serv.process_input(_touch(1, false, Vector2(40, 10)))
	if TacticsCameraResource.is_pinching:
		printerr("FAIL pinch should end when fingers lift")
		ok = false
	else:
		print("OK  pinch ends on lift")

	_reset_pointer_flags()
	TacticsCameraResource.lmb_held = true
	TacticsCameraResource.is_dragging = true
	serv.sync_pointer_state()
	if TacticsCameraResource.lmb_held or TacticsCameraResource.is_dragging:
		printerr("FAIL stuck LMB should clear when button is up")
		ok = false
	else:
		print("OK  stuck LMB clears")

	_reset_pointer_flags()
	quit(0 if ok else 1)


func _touch(index: int, pressed: bool, pos: Vector2) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = pos
	return event


func _reset_pointer_flags() -> void:
	TacticsCameraResource.is_pinching = false
	TacticsCameraResource.lmb_held = false
	TacticsCameraResource.is_dragging = false
	TacticsCameraResource.drag_just_ended = false
	TacticsCameraResource.drag_delta = Vector2.ZERO
	TacticsCameraResource.drag_travel = 0.0
