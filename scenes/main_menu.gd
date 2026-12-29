extends Control

@onready var tournament_button: Button = %TournamentButton
@onready var new_tournament_button: Button = %NewTournamentButton
@onready var practice_button: Button = %PracticeButton
@onready var quit_button: Button = %QuitButton
@onready var name_edit: LineEdit = %NameEdit
@onready var status_hint_label: Label = %StatusHintLabel
@onready var build_date_label: Label = %BuildDateLabel


func _ready() -> void:
	build_date_label.text = Game.BUILD_DATE

	name_edit.max_length = Config.MAX_NAME_LENGTH
	name_edit.placeholder_text = Config.DEFAULT_NAME
	name_edit.text = Config.player_name
	name_edit.text_changed.connect(Config.set_player_name)
	name_edit.text_submitted.connect(func(_text: String): name_edit.release_focus())

	if Game.tournament_active:
		tournament_button.text = "CONTINUE TOURNAMENT"
		new_tournament_button.visible = true
		var next_lvl: Dictionary = Game.LEVELS[clampi(Game.tournament_race_index, 0, Game.LEVELS.size() - 1)]
		var pts: int = int(Game.tournament_points.get("Car4", 0))
		status_hint_label.text = "Race %d/%d: %s  |  Your Points: %d" % [
			Game.tournament_race_index + 1, Game.LEVELS.size(), next_lvl["name"], pts
		]
	else:
		tournament_button.text = "TOURNAMENT"
		new_tournament_button.visible = false
		if Game.tournament_best_wins > 0:
			var t_word: String = "Championship" if Game.tournament_best_wins == 1 else "Championships"
			status_hint_label.text = "%d Circuits  |  %d %s Won" % [Game.LEVELS.size(), Game.tournament_best_wins, t_word]
		else:
			status_hint_label.text = "%d Circuits  |  Score championship points across every race" % Game.LEVELS.size()

	tournament_button.pressed.connect(_on_tournament_pressed)
	new_tournament_button.pressed.connect(_on_new_tournament_pressed)
	practice_button.pressed.connect(_on_practice_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	if OS.has_feature("web"):
		quit_button.visible = false


func _on_tournament_pressed() -> void:
	if Game.tournament_active:
		Game.continue_tournament()
	else:
		Game.start_new_tournament()


func _on_new_tournament_pressed() -> void:
	Game.start_new_tournament()


func _on_practice_pressed() -> void:
	Game.go_to_level_select()


func _on_quit_pressed() -> void:
	get_tree().quit()
