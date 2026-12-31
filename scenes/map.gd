extends Control

## Loads the selected level's track, start grid positions, and AI bot difficulties
## before children run _ready().
func _enter_tree() -> void:
	var level := Game.get_current_level()
	var track_path: String = level["track_scene"]
	var track_node: Track = get_node_or_null("Track")

	if track_node == null or track_node.scene_file_path != track_path:
		var insert_idx := track_node.get_index() if track_node else 1
		if track_node:
			remove_child(track_node)
			track_node.queue_free()
		var packed: PackedScene = load(track_path)
		track_node = packed.instantiate()
		track_node.name = "Track"
		add_child(track_node)
		move_child(track_node, insert_idx)

	track_node.max_laps = int(level.get("max_laps", 2))

	var race_game: RaceGame = get_node_or_null("RaceGame")
	if race_game:
		race_game.track = track_node

	# Place the 4 cars in a staggered 2x2 starting grid just left of the finish line
	var fg: Vector2i = track_node.start_grid_pos
	var start_offsets: Array[Vector2i] = [
		Vector2i(-2, -1),
		Vector2i(-3, 1),
		Vector2i(-4, -1),
		Vector2i(-5, 1),
	]
	var car_names := ["Car", "Car2", "Car3", "Car4"]
	var bot_diffs: Array = level.get("bot_difficulties", [3.0, 7.0, 10.0])
	var bot_idx := 0

	var cars_parent := get_node_or_null("Cars")
	if cars_parent:
		for i in range(car_names.size()):
			var car: Car = cars_parent.get_node_or_null(car_names[i])
			if not car:
				continue
			var g := fg + start_offsets[i]
			car.position = Vector2(g.x * Game.cell_size, g.y * Game.cell_size)
			if Game.mode == Game.Mode.ONLINE and not _setup_online_car(car, i):
				continue
			if car.control_type == Car.Controller.AI:
				var bot := BotDriver.new()
				bot.difficulty = float(bot_diffs[mini(bot_idx, bot_diffs.size() - 1)])
				car.ai = bot
				bot_idx += 1

	if Online.is_client_race():
		var online_race := OnlineRace.new()
		online_race.name = "OnlineRace"
		online_race.game = race_game
		race_game.online_race = online_race
		add_child(online_race)

	var cam: RaceCam = get_node_or_null("RaceCam")
	if cam:
		cam.position = Vector2((fg.x - 4) * Game.cell_size, fg.y * Game.cell_size)


## Sets who drives the car in an online race. Removes it and returns false if nobody does
func _setup_online_car(car: Car, seat: int) -> bool:
	if seat >= Game.online_seats.size():
		$RaceGame.cars.erase(car)
		car.get_parent().remove_child(car)
		car.queue_free()
		return false
	if Online.is_client_race():
		var is_you: bool = seat == int(Online.race["you"])
		car.control_type = Car.Controller.LOCAL if is_you else Car.Controller.REMOTE
	else:
		car.control_type = Car.Controller.AI if Game.online_seats[seat]["is_bot"] else Car.Controller.REMOTE
	return true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Online.is_server():
		Online.server.attach_race($RaceGame)
	TvLink.start_race($RaceGame)
	TvScreen.start_race($RaceGame)


## Called by Gamepad
func get_pad_focus() -> Control:
	return $UILayer/HUD.get_pad_focus()


func _exit_tree() -> void:
	TvLink.end_race($RaceGame)
	TvScreen.end_race($RaceGame)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var hud := get_node_or_null("UILayer/HUD")
		if hud and hud.has_method("toggle_pause"):
			hud.toggle_pause()
