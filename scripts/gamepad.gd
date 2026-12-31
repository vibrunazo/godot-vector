## Gamepad autoload tracks whether the player is using a controller and which one, and gives menus a focused button
extends Node

signal used_changed

## Sticks count as pushed past this. Resting sticks are never exactly at 0, worn ones can be far from it
const STICK_DEADZONE: float = 0.5
const CAMERA_DEADZONE: float = 0.25

## Whether the last input came from a controller instead of touch, mouse or keyboard
var is_used: bool = false
## The controller in use. A single pad can show up as several devices, so it's the one whose buttons are pressed
var device: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_setup_menu_actions()


## Godot's menu actions have no controller buttons to accept and cancel, and only listen to controller 0,
## which isn't always the one in use
func _setup_menu_actions() -> void:
	for button: Array in [["ui_accept", JOY_BUTTON_A], ["ui_text_submit", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var press := InputEventJoypadButton.new()
		press.button_index = button[1]
		InputMap.action_add_event(button[0], press)
	for action in InputMap.get_actions():
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				InputMap.action_erase_event(action, event)
				event.device = -1
				InputMap.action_add_event(action, event)


func _input(event: InputEvent) -> void:
	notice(event)
	if not _is_menu_input(event):
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused and focused.is_visible_in_tree():
		return
	var scene := get_tree().current_scene
	if scene and scene.has_method("get_pad_focus"):
		var control: Control = scene.get_pad_focus()
		if control:
			# the first press only shows where the focus is
			control.grab_focus()
			get_viewport().set_input_as_handled()


## Updates what the player is using. Nodes that consume controller input in _input must call this themselves
func notice(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if event.pressed:
			device = event.device
			_set_used(true)
	elif event is InputEventJoypadMotion:
		if _is_stick_pushed(event) and (device < 0 or device == event.device):
			device = event.device
			_set_used(true)
	elif (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey) and event.pressed:
		_set_used(false)


## Focuses a menu's button when it opens, only for controller players
func focus(control: Control) -> void:
	if is_used and control:
		control.grab_focus()


## Direction held on the left stick or the D-pad, each axis is -1, 0 or 1
func get_aim() -> Vector2i:
	if device < 0:
		return Vector2i.ZERO
	var dpad := Vector2i(
		int(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT)) - int(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT)),
		int(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN)) - int(Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP))
	)
	if dpad != Vector2i.ZERO:
		return dpad
	return stick_to_aim(Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)))


## Nearest of the 8 directions, or zero when the stick is near its center
func stick_to_aim(stick: Vector2) -> Vector2i:
	if stick.length() < STICK_DEADZONE:
		return Vector2i.ZERO
	return Vector2i(Vector2.from_angle(snappedf(stick.angle(), PI / 4.0)).round())


## Right stick, from zero at the edge of the deadzone to length 1
func get_camera_stick() -> Vector2:
	if device < 0:
		return Vector2.ZERO
	var stick := Vector2(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y))
	var strength := clampf(inverse_lerp(CAMERA_DEADZONE, 1.0, stick.length()), 0.0, 1.0)
	return stick.normalized() * strength


## 1 while R1 is held, -1 for L1. The triggers aren't used, some report half pressed at rest
func get_zoom() -> int:
	if device < 0:
		return 0
	return int(Input.is_joy_button_pressed(device, JOY_BUTTON_RIGHT_SHOULDER)) - int(Input.is_joy_button_pressed(device, JOY_BUTTON_LEFT_SHOULDER))


func get_race_hint() -> String:
	var pad_name := Input.get_joy_name(device).to_lower() if device >= 0 else ""
	var is_playstation := false
	for word: String in ["ps3", "ps4", "ps5", "sony", "playstation", "dualshock", "dualsense", "wireless controller"]:
		if pad_name.contains(word) and not pad_name.contains("xbox"):
			is_playstation = true
	return "LEFT STICK: AIM  |  %s: DRIVE  |  RIGHT STICK, %s: CAMERA  |  %s: PAUSE" % (
		["X", "L1, R1", "OPTIONS"] if is_playstation else ["A", "LB, RB", "START"])


func _set_used(new_used: bool) -> void:
	if is_used != new_used:
		is_used = new_used
		used_changed.emit()


func _is_stick_pushed(event: InputEventJoypadMotion) -> bool:
	return event.axis <= JOY_AXIS_RIGHT_Y and absf(event.axis_value) >= STICK_DEADZONE


func _is_menu_input(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return event.pressed and event.button_index in [
			JOY_BUTTON_A, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]
	return event is InputEventJoypadMotion and event.axis <= JOY_AXIS_LEFT_Y and _is_stick_pushed(event)


func _on_joy_connection_changed(joy: int, is_connected_now: bool) -> void:
	if joy == device and not is_connected_now:
		device = -1
		_set_used(false)
