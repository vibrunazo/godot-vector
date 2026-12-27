class_name RaceGame
extends Node


signal update_ui

@export var cam: RaceCam
@export var track: Track
@export var grid: Grid
@export var cars: Array[Car]
var turn = 0
## false while waiting for the player to choose a name
var is_started: bool = false

# Called when the node enters the scene tree for the first time.
func _ready():
	register_cars()

func register_cars():
	for car in cars:
		if car:
			car.finished.connect(on_car_finished.bind(car))
			car.track = track
			car.grid = grid
	GameState.cars = cars

## called by the HUD once the player has chosen a name
func start_game():
	if is_started: return
	is_started = true
	assign_pilot_names()
	request_update_ui()
	await get_tree().create_timer(0.6).timeout
	for car in cars:
		car.distance_score = Game.calculate_car_score(car, track)
	new_turn()

func has_local_player() -> bool:
	return cars.any(func(car: Car): return car.control_type == Car.Controller.LOCAL)

## local players use the name they have chosen, AIs get random mathematicians
func assign_pilot_names():
	var ai_names := PilotNames.pick(cars.size(), [Config.player_name])
	for car in cars:
		if car.control_type == Car.Controller.LOCAL:
			car.pilot_name = Config.player_name
		else:
			car.pilot_name = ai_names.pop_back()

func clicked():
	var mouse = grid.get_global_mouse_position()
	var cell := grid.pix2grid(mouse)
	print('clicked %s' % [cell])
	handle_click_input(cell)

## checks if click was on attempt to input move on the current car
## if so, focus on clicked car and input its move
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

## returns whether the given grid coordinate is near the given target coord
## used by the UI to know if a mouse click was near an object
func is_cell_near(cell: Vector2i, target: Vector2i, tolerance: int = 2) -> bool:
	return abs(cell.x - target.x) <= tolerance and abs(cell.y - target.y) <= tolerance

## returns wheter the given grid coordinate is near given car target vector
## used by UI to know if a mouse click is on the car target
func is_point_near_car_target(cell: Vector2i, car: Car) -> bool:
	var target: Vector2i = car.grid_pos + car.svector
	return abs(cell.x - target.x) <= 2 and abs(cell.y - target.y) <= 2
	
func get_position_inside_tile(tilemap: TileMap, tile_pos: Vector2i, world_pos: Vector2) -> Vector2:
	var v := tilemap.map_to_local(tile_pos)
	var data: TileData = tilemap.get_cell_tile_data(0, tile_pos)
	var tile_size := tilemap.tile_set.tile_size
	var p: Vector2 = world_pos - v + Vector2(tile_size)/2
	var x: int = floor(p.x / (tile_size.x / 3.0))
	var y: int = floor(p.y / (tile_size.y / 3.0))
	var dir: int = get_dir_from_relativepos(x, y)
	var bit: int = data.get_terrain_peering_bit(dir)
	print("relative pos: %s, size: %s, x: %s, y: %s, dir: %s, bit: %s" % [p, tile_size, x, y, dir, bit])
	return p

## returns the direction from the TileSet.CELL_NEIGHBOR Enum 
func get_dir_from_relativepos(x: int, y: int) -> int:
	match [x, y]:
		[0, 0]:
			return TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER
		[1, 0]:
			return TileSet.CELL_NEIGHBOR_TOP_SIDE
		[2, 0]:
			return TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER
		[2, 2]:
			return TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER
	return 0
	
func toggle_fullscreen():
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		
func _input(event):
	if not is_started: return
	if event.is_action_pressed("ui_toggle_fullscreen"):
		toggle_fullscreen()
	if event is InputEventMouseButton and event.button_index == 1 and event.pressed:
		clicked()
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

## received an input from a local player
func local_input(v: Vector2):
	var car: Car = get_car_this_turn()
	if not car.control_type == Car.Controller.LOCAL:
		return
	input_move(v)

## inputs a move on current car
func input_move(v: Vector2i):
	var car: Car = get_car_this_turn()
	var r = car.input_move(v)
	if r:
		car.play_move_audio(turn)
		cam.on_car_started_move()
		await car.turn_end
		car.distance_score = Game.calculate_car_score(car, track)
		next_turn()
#	await get_tree().create_timer(1.0).timeout

func next_turn():
	if not GameState.is_ready: return
	turn += 1
#	await get_tree().create_timer(0.1).timeout
	new_turn.call_deferred()

func new_turn():
	if not GameState.is_ready: return
	var car = get_car_this_turn()
	if not car or car.is_finished:
		next_turn()
		return
	if not car.is_registered:
		await car.registered
	cam.change_car(car)
	calculate_car_positions()
	request_update_ui()
	car.turn_begin()
	if car.control_type == car.Controller.AI and car.ai:
#		if get_car_for_turn(turn - 1).control_type == car.Controller.LOCAL:
#			await await get_tree().create_timer(0.3).timeout
		var input = await car.ai.play_turn()
		input_move(input)

## returns the car who plays in this turn
func get_car_this_turn() -> Car:
	return get_car_for_turn(turn)

## returns the car who plays on givern turn t
func get_car_for_turn(t: int) -> Car:
	return cars[t % cars.size()]
	
func calculate_car_positions():
	var sorted_cars: Array[Car] = cars.duplicate()
	sorted_cars.sort_custom(func(a, b): return a.distance_score > b.distance_score)
	var i = 1
	for car in sorted_cars:
		car.race_pos = i
		i += 1

## returns which position this car is in the race
func find_car_position(car: Car) -> int:
	return car.race_pos

# some car crossed the finish line
func on_car_finished(car: Car):
	print('car %s finished with %s laps' % [car, car.laps])
	if car.laps >= track.max_laps:
		car.is_finished = true
		Engine.time_scale = 5
		check_for_ending()
		GameState.is_sped_up = true
		Config.follow_mode = Config.FOLLOW.NONE
		print('win')

## Checks if all cars are finished, if so ends the game
func check_for_ending():
	for car: Car in cars:
		if not car.is_finished: return
	GameState.is_ready = false
	request_update_ui()
	print('game is over, everyone is finished')

func request_update_ui():
	update_ui.emit()
