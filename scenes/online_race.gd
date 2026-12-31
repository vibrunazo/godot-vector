## Shows a race that is played on the server: plays what the server says on the RaceGame of the Map, in order.
class_name OnlineRace
extends Node

## With more than this waiting, like after the phone was locked, the moves are shown without animation
const MAX_BACKLOG: int = 8

var game: RaceGame
## Seconds the current player still has, 0 when nobody has to choose
var turn_time: float = 0.0
var _serial: int = Online.race_serial


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for car in game.cars:
		# only the server knows what crashes
		car.set_replay_physics_enabled(false)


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


func _show(event: Array) -> void:
	match event[0]:
		"turn":
			turn_time = float(event[2])
			game.begin_server_turn(int(event[1]))
		"move":
			turn_time = 0.0
			var car := game.get_car_for_turn(int(event[1]))
			if not _is_late():
				car.play_server_move(event[2])
				car.play_move_audio(int(event[1]))
				game.cam.on_car_started_move()
		"crash":
			if not _is_late():
				game.cars[int(event[1])].play_server_crash()
		"missed":
			var car := game.cars[int(event[1])]
			if car.control_type == Car.Controller.LOCAL:
				game.checkpoint_missed_notice.emit(car)
		"done":
			var move: Dictionary = event[1]
			var tween := game.cars[int(move["car_idx"])].tween_move
			while tween and tween.is_running() and not _is_late():
				await get_tree().process_frame
				if not is_inside_tree():
					return
			game.apply_server_move(move)
		"sim":
			game.is_simulating_finish = true
			game.simulating_finish_started.emit()
		"finish":
			Online.race["is_finished"] = true
			game.finish_server_race(event[1])


func _is_late() -> bool:
	return Online.events.size() > MAX_BACKLOG
