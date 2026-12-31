## Drives the local car and the camera with a controller, and marks the aimed target
class_name RacePad
extends Node2D

## screen pixels per second with the stick fully pushed
const PAN_SPEED: float = 1400.0
## how many times closer the camera gets in a second
const ZOOM_SPEED: float = 2.5
const AIM_COLOR := Color(1.0, 0.9, 0.35)

@export var game: RaceGame
@export var cam: RaceCam

var _aim_from: Vector2
var _aim_to: Vector2
var _is_aiming: bool = false


func _input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion) or not _is_racing():
		return
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START:
		return # the HUD pauses
	Gamepad.notice(event)
	# keeps it from also pressing or moving between HUD buttons
	get_viewport().set_input_as_handled()
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_A:
			game.local_input(Gamepad.get_aim())
		elif event.button_index == JOY_BUTTON_Y:
			cam.zoom_reset()


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_aim()


func _draw() -> void:
	if not _is_aiming:
		return
	if _aim_from != _aim_to:
		draw_line(_aim_from, _aim_to, Color(AIM_COLOR, 0.5), 6.0, true)
	draw_circle(_aim_to, 14.0, AIM_COLOR)
	draw_arc(_aim_to, 30.0, 0.0, TAU, 32, Color(0, 0, 0, 0.7), 11.0, true)
	draw_arc(_aim_to, 30.0, 0.0, TAU, 32, AIM_COLOR, 6.0, true)


func _is_racing() -> bool:
	return GameState.is_ready and not get_tree().paused and not game.is_simulating_finish and not game.race_over


func _update_camera(delta: float) -> void:
	if get_tree().paused or not (GameState.is_ready or GameState.is_replaying):
		return
	var stick := Gamepad.get_camera_stick()
	if stick != Vector2.ZERO:
		cam.pan_screen(stick * PAN_SPEED * delta)
	var zoom_dir := Gamepad.get_zoom()
	if zoom_dir:
		cam.zoom_center(pow(ZOOM_SPEED, zoom_dir * delta))


func _update_aim() -> void:
	var was_aiming := _is_aiming
	var car := game.get_car_this_turn()
	_is_aiming = Gamepad.is_used and _is_racing() and car.control_type == Car.Controller.LOCAL \
			and car.is_my_turn and not car.is_moving
	var from := _aim_from
	var to := _aim_to
	if _is_aiming:
		from = car.grid2pix(car.grid_pos)
		to = car.grid2pix(car.grid_pos + car.svector + Gamepad.get_aim())
	if was_aiming != _is_aiming or from != _aim_from or to != _aim_to:
		_aim_from = from
		_aim_to = to
		queue_redraw()
