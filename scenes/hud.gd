extends Control

@export var game: RaceGame
@export var cam: RaceCam

@onready var button_center = %ButtonCenter
@onready var button_follow: ButtonSwitch = %ButtonFollow


@onready var name_panel: NamePanel = %NamePanel
@onready var score: Control = $Score

var score_labels: Array[Label]

# Called when the node enters the scene tree for the first time.
func _ready():
	register_signals()
	build_score_labels()
	button_follow.update_state(Config.follow_mode)
	setup_name_panel()

## asks for the player's name before starting, unless only AIs are racing
func setup_name_panel():
	score.hide()
	name_panel.confirmed.connect(_on_name_confirmed)
	if not game.has_local_player():
		name_panel.hide()
		start_race()

func _on_name_confirmed(pilot_name: String):
	Config.set_player_name(pilot_name)
	start_race()

func start_race():
	score.show()
	game.start_game()

func register_signals():
	button_follow.pressed.connect(_on_button_follow_pressed)
	if game:
		game.update_ui.connect(on_ui_update_requested)

func build_score_labels():
	var label: Label = $Score/VBox/Label
	for i in game.cars.size():
		var car: Car = game.cars[i]
		if not car: continue
		var new_label: Label = label.duplicate()
		score_labels.append(new_label)
		$Score/VBox.add_child(new_label)
		# LabelSettings needs to be duplicated else they all share same color
		var settings: LabelSettings = new_label.label_settings.duplicate()
		new_label.label_settings = settings
		settings.font_color = car.color
		settings.font_color.v *= 1.1
		settings.outline_color = car.color
		settings.outline_color.v = 0.1
		settings.outline_color.a = 0.8
		update_car_score(i)
	label.queue_free()
@onready var panel_following = %PanelFollowing

func update_follow_indicator():
	panel_following.visible = Config.follow_mode != Config.FOLLOW.NONE

func on_ui_update_requested():
	for i in game.cars.size():
		var car: Car = game.cars[i]
		if not car: continue
		update_car_score(i)

func update_car_score(i: int):
	var label: Label = score_labels[i]
	var car: Car = game.cars[i]
	var pos: int = game.find_car_position(car)
#	var d = game.track.calculate_car_distance_left(car)
	#var e = ''
	#if car.ai: e = ' e%d' % round(car.ai.effective_difficulty)
	label.text = '%d. %s %s: %d' % [pos, car.pilot_name, car.svector, max(car.laps, 0)]
	label.get_parent().move_child(label, car.race_pos - 1)

func _on_button_zp_pressed():
	if not cam: return
	cam.zoom_in()
	update_follow_indicator()

func _on_button_zm_pressed():
	if not cam: return
	cam.zoom_out()
	update_follow_indicator()

func _on_button_center_pressed():
	if not cam: return
	#if Config.follow_mode:
		#cam.is_following = false
	#else:
	cam.zoom_reset()
	update_follow_indicator()
	

func _on_button_right_pressed():
	var cell_size := game.grid.cell_size
	cam.pan(Vector2(cell_size * 5, 0))
	update_follow_indicator()

func _on_button_left_pressed():
	var cell_size := game.grid.cell_size
	cam.pan(Vector2(-cell_size * 5, 0))
	update_follow_indicator()

func _on_button_up_pressed():
	var cell_size := game.grid.cell_size
	cam.pan(Vector2(0, -cell_size * 5))
	update_follow_indicator()

func _on_button_down_pressed():
	var cell_size := game.grid.cell_size
	cam.pan(Vector2(0, cell_size * 5))
	update_follow_indicator()

func _on_button_follow_pressed() -> void:
	Config.follow_mode = button_follow.state as Config.FOLLOW
	update_follow_indicator()
