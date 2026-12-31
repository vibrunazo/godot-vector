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
			if car.control_type == Car.Controller.AI:
				var bot := BotDriver.new()
				bot.difficulty = float(bot_diffs[mini(bot_idx, bot_diffs.size() - 1)])
				car.ai = bot
				bot_idx += 1

	var cam: RaceCam = get_node_or_null("RaceCam")
	if cam:
		cam.position = Vector2((fg.x - 4) * Game.cell_size, fg.y * Game.cell_size)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
