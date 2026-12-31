## Game autoload with global values, level registry, Tournament/Practice modes, and persistence
extends Node

const BUILD_DATE := "2026-12-31 19:55"
const SAVE_PATH := "user://progress.cfg"

enum Mode { PRACTICE, TOURNAMENT, ONLINE }

const TOURNAMENT_WINNER_POINTS: int = 10
const TOURNAMENT_RUNNER_BASE_POINTS: int = 9
const DEFAULT_CAR_NAMES: Array[String] = ["Car", "Car2", "Car3", "Car4"]
const PLAYER_CAR_NAME: String = "Car4"

var cell_size := 64
var mode: Mode = Mode.PRACTICE
var current_level_index: int = 0
var won_levels: Dictionary = {}

# Saved Tournament progression
var tournament_active: bool = false
var tournament_race_index: int = 0
var tournament_points: Dictionary = { "Car": 0, "Car2": 0, "Car3": 0, "Car4": 0 }
var tournament_best_wins: int = 0

# AI pilot names by car name. Tournament rivals are saved so they stay the same in every race
var tournament_pilots: Dictionary = {}
var practice_pilots: Dictionary = {}
## Who drives each car in an online race: name and is_bot
var online_seats: Array = []

const LEVELS: Array[Dictionary] = [
	{
		"id": "oval_speedway",
		"number": 1,
		"name": "Oval Speedway",
		"difficulty": "Easy",
		"stars": 1,
		"color": Color(0.24, 0.86, 0.48, 1.0),
		"description": "4 corners • Fast warm-up oval",
		"track_scene": "res://scenes/tracks/track_1.tscn",
		"bot_difficulties": [2.0, 4.0, 6.0],
		"max_laps": 2,
		"preview_points": [
			Vector2(6, 3), Vector2(11, 3), Vector2(11, 5), Vector2(6, 5),
		],
		"finish_tile": Vector2(8, 3),
	},
	{
		"id": "l_bend_circuit",
		"number": 2,
		"name": "L-Bend Circuit",
		"difficulty": "Normal",
		"stars": 2,
		"color": Color(0.45, 0.85, 0.25, 1.0),
		"description": "6 corners • Compact stepped circuit",
		"track_scene": "res://scenes/tracks/track_2.tscn",
		"bot_difficulties": [3.0, 5.0, 7.0],
		"max_laps": 2,
		"preview_points": [
			Vector2(5, 2), Vector2(12, 2), Vector2(12, 4),
			Vector2(9, 4), Vector2(9, 6), Vector2(5, 6),
		],
		"finish_tile": Vector2(8, 2),
	},
	{
		"id": "crossroads_eight",
		"number": 3,
		"name": "Crossroads Eight",
		"difficulty": "Medium",
		"stars": 3,
		"color": Color(0.25, 0.78, 0.96, 1.0),
		"description": "Figure-8 crossing • Directional checkpoints",
		"track_scene": "res://scenes/tracks/track_cross.tscn",
		"bot_difficulties": [3.0, 5.0, 7.0],
		"max_laps": 2,
		"preview_points": [
			Vector2(5, 2), Vector2(9, 2), Vector2(9, 6),
			Vector2(12, 6), Vector2(12, 4), Vector2(5, 4),
		],
		"finish_tile": Vector2(7, 2),
	},
	{
		"id": "twin_chicanes",
		"number": 4,
		"name": "Twin Chicanes",
		"difficulty": "Medium+",
		"stars": 3,
		"color": Color(0.95, 0.78, 0.20, 1.0),
		"description": "12 corners • Flowing S-chicanes",
		"track_scene": "res://scenes/tracks/track_3.tscn",
		"bot_difficulties": [3.0, 6.0, 8.0],
		"max_laps": 2,
		"preview_points": [
			Vector2(3, 2), Vector2(7, 2), Vector2(7, 3), Vector2(10, 3),
			Vector2(10, 2), Vector2(13, 2), Vector2(13, 6), Vector2(10, 6),
			Vector2(10, 5), Vector2(7, 5), Vector2(7, 6), Vector2(3, 6),
		],
		"finish_tile": Vector2(5, 2),
	},
	{
		"id": "grand_vector",
		"number": 5,
		"name": "Grand Vector",
		"difficulty": "Hard",
		"stars": 4,
		"color": Color(0.95, 0.45, 0.20, 1.0),
		"description": "16 corners • Classic technical circuit",
		"track_scene": "res://scenes/track.tscn",
		"bot_difficulties": [3.0, 7.0, 10.0],
		"max_laps": 2,
		"preview_points": [
			Vector2(1, 2), Vector2(6, 2), Vector2(6, 4), Vector2(8, 4),
			Vector2(8, 2), Vector2(11, 2), Vector2(11, 1), Vector2(14, 1),
			Vector2(14, 3), Vector2(12, 3), Vector2(12, 4), Vector2(11, 4),
			Vector2(11, 5), Vector2(14, 5), Vector2(14, 7), Vector2(1, 7),
		],
		"finish_tile": Vector2(3, 2),
	},
	{
		"id": "serpent_gauntlet",
		"number": 6,
		"name": "Serpent Gauntlet",
		"difficulty": "Expert",
		"stars": 5,
		"color": Color(0.92, 0.22, 0.42, 1.0),
		"description": "24 corners • Tight switchbacks & chicanes",
		"track_scene": "res://scenes/tracks/track_5.tscn",
		"bot_difficulties": [6.0, 8.0, 10.0],
		"max_laps": 2,
		"preview_points": [
			Vector2(1, 1), Vector2(5, 1), Vector2(5, 4), Vector2(7, 4),
			Vector2(7, 1), Vector2(11, 1), Vector2(11, 3), Vector2(13, 3),
			Vector2(13, 1), Vector2(16, 1), Vector2(16, 4), Vector2(14, 4),
			Vector2(14, 6), Vector2(16, 6), Vector2(16, 8), Vector2(11, 8),
			Vector2(11, 6), Vector2(8, 6), Vector2(8, 8), Vector2(5, 8),
			Vector2(5, 6), Vector2(3, 6), Vector2(3, 8), Vector2(1, 8),
		],
		"finish_tile": Vector2(3, 1),
	},
]


func _ready() -> void:
	print('ini game.gd')
	# Android reports a stylus (S Pen) as a mouse, so mirror it as touch to let it pan the camera like a finger.
	# Set here because Godot ignores the matching project setting on devices with a touchscreen.
	if OS.has_feature("mobile"):
		Input.emulate_touch_from_mouse = true
	_load_progress()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_speed"):
		toggle_debug_speed()


func get_current_level() -> Dictionary:
	var idx := clampi(current_level_index, 0, LEVELS.size() - 1)
	return LEVELS[idx]


func has_next_level() -> bool:
	return current_level_index + 1 < LEVELS.size()


func is_level_won(index: int) -> bool:
	if index < 0 or index >= LEVELS.size():
		return false
	return bool(won_levels.get(LEVELS[index]["id"], false))


func mark_level_won(index: int) -> void:
	if index < 0 or index >= LEVELS.size():
		return
	won_levels[LEVELS[index]["id"]] = true
	_save_progress()


func start_practice_level(index: int) -> void:
	mode = Mode.PRACTICE
	practice_pilots.clear()
	start_level(index)


func start_new_tournament() -> void:
	mode = Mode.TOURNAMENT
	tournament_active = true
	tournament_race_index = 0
	tournament_points = {}
	for n in DEFAULT_CAR_NAMES:
		tournament_points[n] = 0
	tournament_pilots.clear()
	ensure_pilot_names()
	_save_progress()
	start_level(0)


func continue_tournament() -> void:
	if not tournament_active:
		start_new_tournament()
		return
	mode = Mode.TOURNAMENT
	start_level(clampi(tournament_race_index, 0, LEVELS.size() - 1))


## Called on the players' devices and on the server
func start_online_race(index: int, seats: Array) -> void:
	mode = Mode.ONLINE
	online_seats = seats
	start_level(index)


func start_level(index: int) -> void:
	current_level_index = clampi(index, 0, LEVELS.size() - 1)
	if mode != Mode.ONLINE:
		ensure_pilot_names()
	reset_time()
	get_tree().change_scene_to_file("res://scenes/map.tscn")


func reset_time() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	GameState.is_ready = true
	GameState.is_sped_up = false
	GameState.is_replaying = false


func restart_level() -> void:
	start_level(current_level_index)


func next_level() -> void:
	if mode == Mode.TOURNAMENT:
		if tournament_active and tournament_race_index < LEVELS.size():
			continue_tournament()
		else:
			go_to_main_menu()
	elif has_next_level():
		start_level(current_level_index + 1)
	else:
		go_to_level_select()


func go_to_main_menu() -> void:
	Online.leave()
	reset_time()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func go_to_online_menu() -> void:
	reset_time()
	get_tree().change_scene_to_file("res://scenes/online_menu.tscn")


func go_to_level_select() -> void:
	mode = Mode.PRACTICE
	reset_time()
	get_tree().change_scene_to_file("res://scenes/level_select.tscn")


## Calculates Tournament race points from finish rounds:
## - Race winner (standings[0]): 10 points.
## - Other finishers: 9 - (finish_round - winner_round), clamped to >= 0
##   (same round after winner = 9, 1 round after = 8, 3 rounds after = 6;
##   players finishing in the same round earn identical points).
## - Unfinished cars (DNF): 0 points.
func calculate_tournament_race_points(standings: Array[Car], finish_rounds: Dictionary) -> Dictionary:
	var race_pts: Dictionary = {}
	if standings.is_empty():
		return race_pts
	var winner_name := String(standings[0].name)
	var winner_round: int = int(finish_rounds.get(winner_name, 0))
	for rank in range(standings.size()):
		var cname := String(standings[rank].name)
		if rank == 0:
			race_pts[cname] = TOURNAMENT_WINNER_POINTS
		elif finish_rounds.has(cname):
			var round_diff: int = maxi(0, int(finish_rounds[cname]) - winner_round)
			race_pts[cname] = maxi(0, TOURNAMENT_RUNNER_BASE_POINTS - round_diff)
		else:
			race_pts[cname] = 0
	return race_pts


## Awards championship points for a completed Tournament race, advances and saves progress.
func record_tournament_race_result(standings: Array[Car], finish_rounds: Dictionary = {}) -> Dictionary:
	var race_pts: Dictionary = calculate_tournament_race_points(standings, finish_rounds)
	for cname in race_pts:
		tournament_points[cname] = int(tournament_points.get(cname, 0)) + int(race_pts[cname])

	var winner_round: int = 0
	if not standings.is_empty():
		winner_round = int(finish_rounds.get(String(standings[0].name), 0))

	var completed_race_num: int = current_level_index + 1
	tournament_race_index = current_level_index + 1
	var is_final: bool = tournament_race_index >= LEVELS.size()
	if is_final:
		tournament_active = false
		# Check if player (Car4) topped the tournament standings
		var player_pts: int = int(tournament_points.get("Car4", 0))
		var top_pts := player_pts
		for k in tournament_points:
			top_pts = maxi(top_pts, int(tournament_points[k]))
		if player_pts >= top_pts:
			tournament_best_wins += 1

	_save_progress()
	return {
		"race_number": completed_race_num,
		"total_races": LEVELS.size(),
		"race_points": race_pts,
		"finish_rounds": finish_rounds.duplicate(),
		"winner_round": winner_round,
		"total_points": tournament_points.duplicate(),
		"is_final": is_final,
	}


## Gives a random mathematician name to every AI car that has none in the current mode,
## or whose name is the same as the one the player has chosen.
func ensure_pilot_names() -> void:
	var pilots: Dictionary = tournament_pilots if mode == Mode.TOURNAMENT else practice_pilots
	var taken: Array[String] = [Config.player_name]
	var missing: Array[String] = []
	for cname in DEFAULT_CAR_NAMES:
		if cname == PLAYER_CAR_NAME:
			continue
		var pilot: String = str(pilots.get(cname, ""))
		if pilot.is_empty() or pilot.to_lower() == Config.player_name.to_lower():
			missing.append(cname)
		else:
			taken.append(pilot)
	if missing.is_empty():
		return
	var new_names: Array[String] = PilotNames.pick(missing.size(), taken)
	for i in range(missing.size()):
		pilots[missing[i]] = new_names[i]
	if mode == Mode.TOURNAMENT:
		_save_progress()


## Returns the display name of who is driving the car with the given node name.
func get_pilot_name(cname: String) -> String:
	if mode == Mode.ONLINE:
		var seat: int = DEFAULT_CAR_NAMES.find(cname)
		return str(online_seats[seat]["name"]) if seat >= 0 and seat < online_seats.size() else cname
	if cname == PLAYER_CAR_NAME:
		return Config.player_name
	ensure_pilot_names()
	var pilots: Dictionary = tournament_pilots if mode == Mode.TOURNAMENT else practice_pilots
	return str(pilots.get(cname, cname))


func get_sorted_tournament_standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for cname in DEFAULT_CAR_NAMES:
		rows.append({ "name": cname, "points": int(tournament_points.get(cname, 0)) })
	rows.sort_custom(func(a: Dictionary, b: Dictionary): return int(a["points"]) > int(b["points"]))
	return rows


func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		for level in LEVELS:
			var id: String = level["id"]
			if cfg.get_value("won", id, false):
				won_levels[id] = true
		tournament_active = bool(cfg.get_value("tournament", "active", false))
		tournament_race_index = clampi(int(cfg.get_value("tournament", "race_index", 0)), 0, LEVELS.size() - 1)
		tournament_best_wins = int(cfg.get_value("tournament", "best_wins", 0))
		for n in DEFAULT_CAR_NAMES:
			tournament_points[n] = int(cfg.get_value("tournament_points", n, 0))
			var pilot: String = str(cfg.get_value("tournament_pilots", n, ""))
			if not pilot.is_empty():
				tournament_pilots[n] = pilot
		if tournament_race_index >= LEVELS.size():
			tournament_active = false


func _save_progress() -> void:
	var cfg := ConfigFile.new()
	for id in won_levels:
		cfg.set_value("won", id, bool(won_levels[id]))
	cfg.set_value("tournament", "active", tournament_active)
	cfg.set_value("tournament", "race_index", tournament_race_index)
	cfg.set_value("tournament", "best_wins", tournament_best_wins)
	for n in DEFAULT_CAR_NAMES:
		cfg.set_value("tournament_points", n, int(tournament_points.get(n, 0)))
		if tournament_pilots.has(n):
			cfg.set_value("tournament_pilots", n, tournament_pilots[n])
	cfg.save(SAVE_PATH)


func grid2pix(g: Vector2) -> Vector2:
	return g * cell_size


func pix2grid(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x / cell_size), roundi(p.y / cell_size))


func toggle_debug_speed():
	if Engine.time_scale > 1:
		Engine.time_scale = 1
	else:
		Engine.time_scale = 10


## Calculates score of given car on given track (Figure-8 crossing safe).
func calculate_car_score(car: Car, track: Track) -> float:
	var lap_offset: float = track.get_car_lap_offset(car)
	var score: float = lap_offset + car.laps * track.length
	return score
