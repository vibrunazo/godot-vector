## Shows a race that is played on the server: plays what the server says on the RaceGame of the Map, in order.
## The player's own moves are shown right away, without waiting for the server. If it decides something else,
## the car goes back and does that instead.
class_name OnlineRace
extends Node

## With more than this waiting, like after the phone was locked, the moves are shown without animation
const MAX_BACKLOG: int = 8
const ROLLBACK_TIME: float = 0.15

var game: RaceGame
## Seconds the current player still has, 0 when nobody has to choose
var turn_time: float = 0.0
## The player's move that was already shown, until the server ends that turn
var _predicted_turn: int = -1
var _predicted_input: Vector2i
var _has_predicted_crash: bool = false
var _serial: int = Online.race_serial


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for car in game.cars:
		car.is_server_driven = true
		car.crash_predicted.connect(_on_crash_predicted.bind(car))


func _process(delta: float) -> void:
	turn_time = maxf(0.0, turn_time - delta)


## Called by the RaceGame when it is ready
func start() -> void:
	for move: Dictionary in Online.race.get("moves", []):
		game.apply_server_move(move)
	while is_inside_tree() and _serial == Online.race_serial and not game.race_over:
		if Online.events.is_empty():
			await get_tree().process_frame
		else:
			await _show(Online.events.pop_front())


## The player chose a move
func make_move(input: Vector2i) -> void:
	# while reconnecting the server would never get it
	if Online.state != Online.State.JOINED:
		return
	Online.send(["move", game.turn, input.x, input.y])
	_predicted_turn = game.turn
	_predicted_input = input
	_has_predicted_crash = false
	_show_move(game.turn, input)


func _show_move(turn: int, input: Vector2i) -> void:
	var car := game.get_car_for_turn(turn)
	car.play_server_move(input)
	car.play_move_audio(turn)
	game.cam.on_car_started_move()


func _on_crash_predicted(car: Car) -> void:
	var is_own_move: bool = _predicted_turn == game.turn and car == game.get_car_this_turn()
	if is_own_move and car.is_moving and not _has_predicted_crash:
		_has_predicted_crash = true
		car.play_server_crash()


func _show(event: Array) -> void:
	match event[0]:
		"turn":
			turn_time = float(event[2])
			game.begin_server_turn(int(event[1]))
		"move":
			turn_time = 0.0
			var turn := int(event[1])
			if turn == _predicted_turn and event[2] == _predicted_input:
				return # already on screen
			# after a wrong prediction, like when the time ran out first, this starts again from the right place
			_predicted_turn = -1
			_has_predicted_crash = false
			if not _is_late():
				_show_move(turn, event[2])
		"crash":
			if not _is_late() and not _has_predicted_crash:
				game.cars[int(event[1])].play_server_crash()
		"missed":
			var car := game.cars[int(event[1])]
			if car.control_type == Car.Controller.LOCAL:
				game.checkpoint_missed_notice.emit(car)
		"done":
			var move: Dictionary = event[1]
			var car := game.cars[int(move["car_idx"])]
			if _has_predicted_crash and not move["crashed"]:
				car.tween_move = car.create_tween()
				car.tween_move.tween_property(car, "position", car.grid2pix(move["to_grid"]), ROLLBACK_TIME)
			while car.tween_move and car.tween_move.is_running() and not _is_late():
				await get_tree().process_frame
				if not is_inside_tree():
					return
			_predicted_turn = -1
			_has_predicted_crash = false
			game.apply_server_move(move)
		"sim":
			game.is_simulating_finish = true
			game.simulating_finish_started.emit()
		"finish":
			Online.race["is_finished"] = true
			game.finish_server_race(event[1])


func _is_late() -> bool:
	return Online.events.size() > MAX_BACKLOG
