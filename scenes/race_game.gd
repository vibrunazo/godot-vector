class_name RaceGame
extends Node


signal update_ui
signal turn_started(car: Car)
signal move_started(car: Car, input: Vector2i)
signal move_finished(move: Dictionary)
signal simulating_finish_started
signal checkpoint_missed_notice(car: Car)
signal race_finished(winner: Car, standings: Array[Car], tournament_summary: Dictionary)
signal replay_started
signal replay_ended
signal replay_updated

enum ReplayCamMode { OVERVIEW, FOLLOW_PLAYER, FREE }

@export var cam: RaceCam
@export var track: Track
@export var grid: Grid
@export var cars: Array[Car]
var turn: int = 0
## Only on the devices of online players, where the server plays the race and this shows it
var online_race: OnlineRace
## Set by the HUD while a menu is open. Online races are not paused by it
var is_menu_open: bool = false
var winner: Car = null
var finish_order: Array[Car] = []
var finish_rounds: Dictionary = {}
var is_simulating_finish: bool = false
var race_over: bool = false
var _sim_turns: int = 0

# Replay recording & playback state
const REPLAY_ROUND_DURATION: float = 0.42
const REPLAY_SPEEDS: Array[float] = [0.5, 1.0, 2.0, 4.0]
var replay_initial_positions: Array[Vector2i] = []
var replay_rounds: Array = [] # Array of Array[Dictionary], indexed by round
var is_replaying: bool = false
var replay_paused: bool = false
var replay_speed_index: int = 1
var replay_round: int = 0
var replay_progress: float = 0.0
var replay_cam_mode: ReplayCamMode = ReplayCamMode.OVERVIEW
var _replay_finish_order: Array[Car] = []
var _final_car_snapshots: Array[Dictionary] = []
var _replay_crash_audio_played: Dictionary = {}

const MAX_SIM_TURNS: int = 900
const TAP_MAX_DRAG: float = 16.0
var _active_touches: Dictionary = {}
var _tap_candidate: bool = false
var _tap_start_pos: Vector2 = Vector2.ZERO


func _ready():
	get_tree().paused = false
	Engine.time_scale = 1.0
	GameState.is_ready = true
	GameState.is_sped_up = false
	GameState.is_replaying = false
	winner = null
	finish_order.clear()
	finish_rounds.clear()
	is_simulating_finish = false
	race_over = false
	_sim_turns = 0
	replay_initial_positions.clear()
	replay_rounds.clear()
	is_replaying = false
	replay_paused = false
	replay_round = 0
	replay_progress = 0.0
	_final_car_snapshots.clear()
	register_cars()
	if cam and not cam.manual_camera_moved.is_connected(_on_cam_manual_moved):
		cam.manual_camera_moved.connect(_on_cam_manual_moved)
	await get_tree().create_timer(0.6).timeout
	start_game()


func register_cars():
	for car in cars:
		if car:
			car.finished.connect(on_car_finished.bind(car))
			car.missed_checkpoint.connect(_on_car_missed_checkpoint.bind(car))
			car.track = track
			car.grid = grid
			car.pilot_name = Game.get_pilot_name(String(car.name))
	GameState.cars = cars


func start_game():
	replay_initial_positions.clear()
	replay_rounds.clear()
	for car in cars:
		car.distance_score = Game.calculate_car_score(car, track)
		replay_initial_positions.append(car.grid_pos)
	if online_race:
		online_race.start()
	else:
		new_turn()


func clicked():
	var mouse = grid.get_global_mouse_position()
	var cell := grid.pix2grid(mouse)
	print('clicked %s' % [cell])
	handle_click_input(cell)


func clicked_at(screen_pos: Vector2):
	var world_pos: Vector2 = grid.get_canvas_transform().affine_inverse() * screen_pos
	var cell := grid.pix2grid(world_pos)
	print('clicked %s' % [cell])
	handle_click_input(cell)


func _is_point_on_ui_button(screen_pos: Vector2) -> bool:
	var root := get_tree().current_scene
	if not root:
		return false
	return _has_button_at(root, screen_pos)


func _has_button_at(node: Node, screen_pos: Vector2) -> bool:
	if node is BaseButton and node.is_visible_in_tree():
		if node.get_global_rect().has_point(screen_pos):
			return true
	for child in node.get_children():
		if _has_button_at(child, screen_pos):
			return true
	return false


func handle_click_input(cell: Vector2i):
	var car: Car = get_car_this_turn()
	if car.control_type != Car.Controller.LOCAL: return
	var target: Vector2i = car.grid_pos + car.svector
	var is_click_on_target: bool = is_cell_near(cell, target)
	if is_cell_near(cell, car.grid_pos) or is_click_on_target:
		if is_click_on_target and (cam.is_focused or not Config.auto_focus):
			var input := cell - target
			print('clicked focused input %s' % input)
			input = input.clamp(Vector2i(-1, -1), Vector2i(1, 1))
			input_move(input)
		else:
			cam.focus_player()


func is_cell_near(cell: Vector2i, target: Vector2i, tolerance: int = 2) -> bool:
	return abs(cell.x - target.x) <= tolerance and abs(cell.y - target.y) <= tolerance


func is_point_near_car_target(cell: Vector2i, car: Car) -> bool:
	var target: Vector2i = car.grid_pos + car.svector
	return abs(cell.x - target.x) <= 2 and abs(cell.y - target.y) <= 2


func toggle_fullscreen():
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _input(event):
	if event.is_action_pressed("ui_toggle_fullscreen"):
		toggle_fullscreen()
	if get_tree().paused or is_menu_open or not GameState.is_ready or is_simulating_finish or race_over:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_active_touches[event.index] = event.position
			if _active_touches.size() == 1:
				_tap_candidate = true
				_tap_start_pos = event.position
			else:
				_tap_candidate = false
		else:
			_active_touches.erase(event.index)
			if _active_touches.is_empty() and _tap_candidate:
				_tap_candidate = false
				if not _is_point_on_ui_button(event.position):
					clicked_at(event.position)
	elif event is InputEventScreenDrag:
		if _active_touches.has(event.index):
			_active_touches[event.index] = event.position
			if _tap_candidate and _tap_start_pos.distance_to(event.position) > TAP_MAX_DRAG:
				_tap_candidate = false
	# Android reports a stylus (S Pen) as a mouse. On mobile those events also arrive as touches, handled above.
	elif event is InputEventMouseButton and event.button_index == 1 and event.pressed and not Input.emulate_touch_from_mouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if not _is_point_on_ui_button(event.position):
			clicked()
	# Controllers are read by RacePad. A stick at rest sends motion events all the time, which here would
	# count as a released direction and move the car
	if not event is InputEventKey:
		return
	if event.is_action("ui_down_left") and not event.is_pressed():
		local_input(Vector2(-1, 1))
	if event.is_action("ui_down") and not event.is_pressed():
		local_input(Vector2(0, 1))
	if event.is_action("ui_down_right") and not event.is_pressed():
		local_input(Vector2(1, 1))

	if event.is_action("ui_left") and not event.is_pressed():
		local_input(Vector2(-1, 0))
	if event.is_action("ui_center") and not event.is_pressed():
		local_input(Vector2(0, 0))
	if event.is_action("ui_right") and not event.is_pressed():
		local_input(Vector2(1, 0))

	if event.is_action("ui_up_left") and not event.is_pressed():
		local_input(Vector2(-1, -1))
	if event.is_action("ui_up") and not event.is_pressed():
		local_input(Vector2(0, -1))
	if event.is_action("ui_up_right") and not event.is_pressed():
		local_input(Vector2(1, -1))


func local_input(v: Vector2):
	var car: Car = get_car_this_turn()
	if is_menu_open or not car.control_type == Car.Controller.LOCAL:
		return
	input_move(v)


func input_move(v: Vector2i):
	var car: Car = get_car_this_turn()
	if online_race:
		if turn_is_open():
			online_race.make_move(v)
		return
	var car_idx: int = cars.find(car)
	var move_round: int = get_current_round()
	var move_turn: int = turn
	var from_grid: Vector2i = car.grid_pos
	var attempted_vec: Vector2i = car.svector + v
	var r = car.input_move(v)
	if r:
		move_started.emit(car, v)
		car.play_move_audio(turn)
		if not is_simulating_finish:
			cam.on_car_started_move()
		await car.turn_end
		car.distance_score = Game.calculate_car_score(car, track)
		var move: Dictionary = {
			"car_idx": car_idx,
			"turn": move_turn,
			"from_grid": from_grid,
			"to_grid": car.grid_pos,
			"move_vec": car.grid_pos - from_grid,
			"attempted_vec": attempted_vec,
			"crashed": car.last_turn_crashed,
			"svector_after": car.svector,
			"laps_after": car.laps,
			"finished_after": car.is_finished,
			"score_after": car.distance_score,
		}
		_record_replay_move(move_round, move)
		move_finished.emit(move)
		next_turn()


func _record_replay_move(round_idx: int, move_entry: Dictionary) -> void:
	while replay_rounds.size() <= round_idx:
		replay_rounds.append([])
	(replay_rounds[round_idx] as Array).append(move_entry)


func next_turn():
	if not GameState.is_ready or race_over:
		return
	if is_simulating_finish:
		_sim_turns += 1
		if _sim_turns >= MAX_SIM_TURNS:
			_finalize_race()
			return
	turn += 1
	new_turn.call_deferred()


func get_current_round() -> int:
	@warning_ignore("integer_division")
	return turn / maxi(1, cars.size())


func get_winner_finish_round() -> int:
	if finish_order.is_empty():
		return -1
	return int(finish_rounds.get(String(finish_order[0].name), 0))


func new_turn():
	if not GameState.is_ready or race_over:
		return
	var guard := 0
	while guard < cars.size():
		var c := get_car_this_turn()
		if c and not c.is_finished:
			break
		turn += 1
		guard += 1
	if _unfinished_count() == 0:
		_finalize_race()
		return
	# In Tournament mode, if only 1 car remains and it can no longer score > 0 points (>= 9 rounds behind winner), finalize now.
	if Game.mode == Game.Mode.TOURNAMENT and finish_order.size() >= 1 and _unfinished_count() == 1:
		if get_current_round() - get_winner_finish_round() >= Game.TOURNAMENT_RUNNER_BASE_POINTS:
			_finalize_race()
			return
	var car = get_car_this_turn()
	if not car or car.is_finished:
		_finalize_race()
		return
	if not car.is_registered:
		await car.registered
	if not is_simulating_finish:
		cam.change_car(car)
	calculate_car_positions()
	request_update_ui()
	car.turn_begin()
	turn_started.emit(car)
	if car.control_type == car.Controller.AI and car.ai:
		var input = await car.ai.play_turn()
		if not GameState.is_ready or race_over:
			return
		input_move(input)


## Whether the car of this turn has yet to choose its move
func turn_is_open() -> bool:
	var car := get_car_this_turn()
	return car.is_my_turn and not car.is_moving


func get_car_this_turn() -> Car:
	return get_car_for_turn(turn)


func get_car_for_turn(t: int) -> Car:
	return cars[t % cars.size()]


## Ranks already-finished cars strictly in chronological crossing order, then remaining cars by track progress.
func calculate_car_positions():
	var ordered: Array[Car] = []
	for c in finish_order:
		if c:
			ordered.append(c)
	var racing: Array[Car] = []
	for c in cars:
		if c and not finish_order.has(c):
			racing.append(c)
	racing.sort_custom(func(a: Car, b: Car): return a.distance_score > b.distance_score)
	for c in racing:
		ordered.append(c)
	for i in range(ordered.size()):
		ordered[i].race_pos = i + 1


func find_car_position(car: Car) -> int:
	return car.race_pos


func _unfinished_count() -> int:
	var n := 0
	for c in cars:
		if c and not c.is_finished:
			n += 1
	return n


func _all_local_finished() -> bool:
	var has_local := false
	for c in cars:
		if c and c.control_type != Car.Controller.AI:
			has_local = true
			if not c.is_finished:
				return false
	return has_local


func _on_car_missed_checkpoint(car: Car) -> void:
	if car.control_type == Car.Controller.LOCAL:
		checkpoint_missed_notice.emit(car)


## Called when any car crosses the finish line with valid checkpoints.
func on_car_finished(car: Car):
	print('car %s finished with %s laps' % [car, car.laps])
	if race_over or car.is_finished:
		return
	if car.laps < track.max_laps:
		calculate_car_positions()
		request_update_ui()
		return

	# Car completed the race! Record exact crossing order & round, then ghost it so others can finish cleanly.
	car.is_finished = true
	finish_order.append(car)
	finish_rounds[String(car.name)] = get_current_round()
	var area: Area2D = car.get_node_or_null("Area2D")
	if area:
		area.set_deferred("monitoring", false)
		area.set_deferred("monitorable", false)
	car.modulate.a = 0.6
	if car.car_history:
		car.car_history.hide_dots()
	if car.selection_sprite:
		car.selection_sprite.visible = false

	calculate_car_positions()
	request_update_ui()

	var remaining := _unfinished_count()
	if remaining == 0:
		_finalize_race()
		return

	if Game.mode == Game.Mode.TOURNAMENT:
		# In Tournament, every car's finish round determines its points (winner=10, others=max(0, 9 - round_diff)).
		# Only finalize early with 1 car left if it is already >= 9 rounds behind the winner (0 pts guaranteed).
		if remaining == 1 and get_current_round() - get_winner_finish_round() >= Game.TOURNAMENT_RUNNER_BASE_POINTS:
			_finalize_race()
			return
		if _all_local_finished() and not is_simulating_finish:
			_start_finish_simulation()
	else:
		# In Practice, once at most 1 unfinished car remains, all 4 places are decided.
		if remaining <= 1:
			_finalize_race()
			return
		if _all_local_finished() and not is_simulating_finish:
			_start_finish_simulation()


## Called by the server when a player left and a bot got the car
func check_players_finished() -> void:
	if finish_order.size() > 0 and not race_over and not is_simulating_finish and _all_local_finished():
		_start_finish_simulation()


## An online player's turn or a rival's, the server waits for the move
func begin_server_turn(new_turn_number: int) -> void:
	turn = new_turn_number
	var car := get_car_this_turn()
	if not is_simulating_finish:
		cam.change_car(car)
	calculate_car_positions()
	request_update_ui()
	car.turn_begin()


## The result of a move in an online race
func apply_server_move(move: Dictionary) -> void:
	turn = int(move["turn"])
	_record_replay_move(get_current_round(), move)
	_apply_recorded_move(move, false)
	var car: Car = cars[int(move["car_idx"])]
	if car.is_finished and not finish_order.has(car):
		finish_order.append(car)
		finish_rounds[String(car.name)] = get_current_round()
		# others can drive through it, as on the server
		car.set_replay_physics_enabled(false)
	car.end_server_move()
	calculate_car_positions()
	request_update_ui()


## Order has the index of every car, from first to last
func finish_server_race(order: Array) -> void:
	race_over = true
	is_simulating_finish = false
	GameState.is_ready = false
	var standings: Array[Car] = []
	for i: int in order:
		standings.append(cars[i])
		cars[i].race_pos = standings.size()
	winner = standings[0]
	request_update_ui()
	race_finished.emit(winner, standings, {})


func _start_finish_simulation() -> void:
	is_simulating_finish = true
	_sim_turns = 0
	GameState.is_sped_up = true
	Engine.time_scale = 20.0
	for c in cars:
		if c and not c.is_finished and c.control_type == Car.Controller.AI:
			c.anim_speed = 0.08
	print('Player finished! Fast-simulating remaining AI cars for true finish order...')
	simulating_finish_started.emit()


func _finalize_race() -> void:
	if race_over:
		return
	race_over = true
	is_simulating_finish = false
	GameState.is_ready = false
	GameState.is_sped_up = false
	Engine.time_scale = 1.0

	# Update scores for any sole remaining unfinished car (guaranteed last) or fallback
	for c in cars:
		if c and not c.is_finished:
			c.distance_score = Game.calculate_car_score(c, track)

	calculate_car_positions()
	request_update_ui()

	var standings: Array[Car] = []
	for c in finish_order:
		if c:
			standings.append(c)
	var unfinished: Array[Car] = []
	for c in cars:
		if c and not finish_order.has(c):
			unfinished.append(c)
	unfinished.sort_custom(func(a: Car, b: Car): return a.distance_score > b.distance_score)
	for c in unfinished:
		standings.append(c)

	if standings.is_empty():
		return
	winner = standings[0]
	if winner.control_type == Car.Controller.LOCAL:
		Game.mark_level_won(Game.current_level_index)

	var tournament_summary: Dictionary = {}
	if Game.mode == Game.Mode.TOURNAMENT:
		tournament_summary = Game.record_tournament_race_result(standings, finish_rounds)

	print('Race finalized! True finish order: %s' % [standings.map(func(c: Car): return c.name)])
	race_finished.emit(winner, standings, tournament_summary)


func request_update_ui():
	update_ui.emit()


# ==============================================================================
# RACE REPLAY SYSTEM
# ==============================================================================

func has_replay() -> bool:
	return not replay_rounds.is_empty()


func get_replay_total_rounds() -> int:
	return replay_rounds.size()


func get_replay_speed() -> float:
	return REPLAY_SPEEDS[clampi(replay_speed_index, 0, REPLAY_SPEEDS.size() - 1)]


func get_replay_cam_label() -> String:
	match replay_cam_mode:
		ReplayCamMode.OVERVIEW:
			return "CAM: ALL"
		ReplayCamMode.FOLLOW_PLAYER:
			return "CAM: YOU"
		_:
			return "CAM: FREE"


func _on_cam_manual_moved() -> void:
	if is_replaying and replay_cam_mode != ReplayCamMode.FREE:
		replay_cam_mode = ReplayCamMode.FREE
		replay_updated.emit()


func start_replay() -> void:
	if not has_replay():
		return
	if not is_replaying:
		_capture_final_snapshots()
	is_replaying = true
	GameState.is_replaying = true
	replay_paused = false
	replay_speed_index = 1
	replay_cam_mode = ReplayCamMode.OVERVIEW
	_replay_crash_audio_played.clear()

	for c in cars:
		if not c:
			continue
		c.set_replay_physics_enabled(false)
		if c.selection_sprite:
			c.selection_sprite.visible = false
		if c.car_history:
			c.car_history.hide_dots()
			c.car_history.hide_target()

	_apply_replay_state_at_round(0)
	if cam:
		cam.fit_track_overview(track)
	replay_started.emit()
	replay_updated.emit()


func stop_replay() -> void:
	if not is_replaying:
		return
	is_replaying = false
	GameState.is_replaying = false
	replay_paused = false
	_restore_final_snapshots()
	calculate_car_positions()
	request_update_ui()
	replay_ended.emit()


func toggle_replay_pause() -> void:
	if not is_replaying:
		return
	if replay_paused and replay_round >= replay_rounds.size():
		_apply_replay_state_at_round(0)
		replay_paused = false
	else:
		replay_paused = not replay_paused
	replay_updated.emit()


func restart_replay() -> void:
	if not is_replaying:
		return
	_apply_replay_state_at_round(0)
	replay_paused = false
	if replay_cam_mode == ReplayCamMode.OVERVIEW and cam:
		cam.fit_track_overview(track)
	elif replay_cam_mode == ReplayCamMode.FOLLOW_PLAYER and cam:
		var pcar := _get_local_car()
		if pcar:
			cam.follow_replay_target(pcar.position, 1.0, true)
	replay_updated.emit()


func seek_replay(target_round: int, pause_after: bool = false) -> void:
	if not is_replaying:
		return
	var clamped := clampi(target_round, 0, replay_rounds.size())
	_apply_replay_state_at_round(clamped)
	if pause_after or clamped >= replay_rounds.size():
		replay_paused = true
	if replay_cam_mode == ReplayCamMode.FOLLOW_PLAYER and cam:
		var pcar := _get_local_car()
		if pcar:
			cam.follow_replay_target(pcar.position, 1.0, true)
	replay_updated.emit()


func step_replay(delta_rounds: int) -> void:
	if not is_replaying:
		return
	seek_replay(replay_round + delta_rounds, true)


func cycle_replay_speed() -> void:
	if not is_replaying:
		return
	replay_speed_index = (replay_speed_index + 1) % REPLAY_SPEEDS.size()
	replay_updated.emit()


func cycle_replay_camera() -> void:
	if not is_replaying:
		return
	if replay_cam_mode == ReplayCamMode.OVERVIEW:
		replay_cam_mode = ReplayCamMode.FOLLOW_PLAYER
		var pcar := _get_local_car()
		if cam and pcar:
			cam.follow_replay_target(pcar.position, 1.0, true)
	else:
		replay_cam_mode = ReplayCamMode.OVERVIEW
		if cam:
			cam.fit_track_overview(track)
	replay_updated.emit()


func _get_local_car() -> Car:
	for c in cars:
		if c and c.control_type == Car.Controller.LOCAL:
			return c
	return cars[0] if not cars.is_empty() else null


func _capture_final_snapshots() -> void:
	_final_car_snapshots.clear()
	for c in cars:
		if not c:
			_final_car_snapshots.append({})
			continue
		_final_car_snapshots.append({
			"grid_pos": c.grid_pos,
			"position": c.position,
			"svector": c.svector,
			"history": c.history.duplicate(),
			"laps": c.laps,
			"is_finished": c.is_finished,
			"distance_score": c.distance_score,
			"modulate": c.modulate,
		})


func _restore_final_snapshots() -> void:
	for i in range(mini(cars.size(), _final_car_snapshots.size())):
		var c: Car = cars[i]
		var snap: Dictionary = _final_car_snapshots[i]
		if not c or snap.is_empty():
			continue
		c.grid_pos = snap["grid_pos"]
		c.position = snap["position"]
		c.svector = snap["svector"]
		c.history.clear()
		for hv in snap["history"]:
			c.history.append(hv)
		c.laps = snap["laps"]
		c.is_finished = snap["is_finished"]
		c.distance_score = snap["distance_score"]
		c.modulate = snap["modulate"]
		c.update_draw()


func _apply_replay_state_at_round(target_round: int) -> void:
	replay_round = clampi(target_round, 0, replay_rounds.size())
	replay_progress = 0.0
	_replay_crash_audio_played.clear()
	_replay_finish_order.clear()

	for i in range(cars.size()):
		var c: Car = cars[i]
		if not c:
			continue
		var start_g: Vector2i = replay_initial_positions[i] if i < replay_initial_positions.size() else c.ini_grid_pos
		c.ini_grid_pos = start_g
		c.grid_pos = start_g
		c.svector = Vector2i.ZERO
		c.history.clear()
		c.laps = -1
		c.is_finished = false
		c.modulate = Color(1, 1, 1, 1)
		c.update_pos_from_grid()
		c.distance_score = Game.calculate_car_score(c, track)

	for ri in range(replay_round):
		var moves: Array = replay_rounds[ri]
		for m in moves:
			_apply_recorded_move(m, false)

	for c in cars:
		if c:
			c.update_pos_from_grid()
			c.update_draw()

	_update_replay_positions()
	request_update_ui()


func _apply_recorded_move(m: Dictionary, play_audio: bool) -> void:
	var c_idx: int = int(m["car_idx"])
	if c_idx < 0 or c_idx >= cars.size():
		return
	var c: Car = cars[c_idx]
	if not c:
		return
	var crashed: bool = bool(m["crashed"])
	c.grid_pos = m["to_grid"]
	if not crashed:
		var mv: Vector2i = m["move_vec"]
		c.history.append(mv)
		if play_audio and get_replay_speed() <= 2.0:
			c.play_replay_move_audio(Vector2(mv).length(), int(m["turn"]))
	c.svector = m["svector_after"]
	c.laps = int(m["laps_after"])
	c.is_finished = bool(m["finished_after"])
	c.distance_score = float(m["score_after"])
	c.modulate = Color(1, 1, 1, 0.6) if c.is_finished else Color(1, 1, 1, 1.0)
	if c.is_finished and not _replay_finish_order.has(c):
		_replay_finish_order.append(c)


func _update_replay_positions() -> void:
	var ordered: Array[Car] = []
	for c in _replay_finish_order:
		if c:
			ordered.append(c)
	var racing: Array[Car] = []
	for c in cars:
		if c and not _replay_finish_order.has(c):
			racing.append(c)
	racing.sort_custom(func(a: Car, b: Car): return a.distance_score > b.distance_score)
	for c in racing:
		ordered.append(c)
	for i in range(ordered.size()):
		ordered[i].race_pos = i + 1


func _process(delta: float) -> void:
	if not is_replaying or get_tree().paused:
		return

	if not replay_paused and replay_round < replay_rounds.size():
		var speed := get_replay_speed()
		replay_progress += (minf(delta, 0.05) * speed) / REPLAY_ROUND_DURATION
		var round_advanced := false
		while replay_progress >= 1.0 and replay_round < replay_rounds.size():
			var moves: Array = replay_rounds[replay_round]
			for m in moves:
				_apply_recorded_move(m, true)
			for c in cars:
				if c:
					c.update_pos_from_grid()
					c.update_draw()
			replay_round += 1
			replay_progress -= 1.0
			_replay_crash_audio_played.clear()
			round_advanced = true
			if replay_round >= replay_rounds.size():
				replay_round = replay_rounds.size()
				replay_progress = 0.0
				replay_paused = true
				break
		if round_advanced:
			_update_replay_positions()
			request_update_ui()
			replay_updated.emit()

	# Smooth simultaneous interpolation for all cars moving in the current replay round
	if replay_round < replay_rounds.size():
		var t := clampf(replay_progress, 0.0, 1.0)
		var smooth_t := t * t * (3.0 - 2.0 * t)
		var moves: Array = replay_rounds[replay_round]
		for m in moves:
			var c_idx: int = int(m["car_idx"])
			if c_idx < 0 or c_idx >= cars.size():
				continue
			var c: Car = cars[c_idx]
			if not c:
				continue
			var from_px: Vector2 = c.grid2pix(m["from_grid"])
			if bool(m["crashed"]):
				var attempt_px: Vector2 = c.grid2pix(m["attempted_vec"])
				var impact_px: Vector2 = from_px + attempt_px * 0.35
				if t < 0.45:
					c.position = from_px.lerp(impact_px, t / 0.45)
					c.modulate = Color(1.0, 1.0, 1.0, 1.0)
				else:
					if not _replay_crash_audio_played.has(c_idx):
						_replay_crash_audio_played[c_idx] = true
						if not replay_paused and get_replay_speed() <= 2.0:
							c.play_replay_crash_audio()
					var back_t := (t - 0.45) / 0.55
					c.position = impact_px.lerp(from_px, back_t)
					c.modulate = Color(1.4, 0.4, 0.4, 1.0).lerp(Color(1.0, 1.0, 1.0, 1.0), back_t)
			else:
				var to_px: Vector2 = c.grid2pix(m["to_grid"])
				c.position = from_px.lerp(to_px, smooth_t)

	if replay_cam_mode == ReplayCamMode.FOLLOW_PLAYER and cam:
		var pcar := _get_local_car()
		if pcar:
			cam.follow_replay_target(pcar.position, delta, false)
