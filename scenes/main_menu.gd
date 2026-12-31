extends Control

## Where the name field goes while typing, so on-screen keyboards don't cover it.
## In landscape they can hide the bottom two thirds of the screen.
const NAME_TYPING_Y: float = 120.0

@onready var tournament_button: Button = %TournamentButton
@onready var new_tournament_button: Button = %NewTournamentButton
@onready var practice_button: Button = %PracticeButton
@onready var online_button: Button = %OnlineButton
@onready var quit_button: Button = %QuitButton
@onready var menu_container: Control = $CenterContainer
@onready var name_edit: LineEdit = %NameEdit
@onready var status_hint_label: Label = %StatusHintLabel
@onready var build_date_label: Label = %BuildDateLabel

var _keyboard_was_open: bool = false
var _menu_tween: Tween


func _ready() -> void:
	set_process(false)
	build_date_label.text = Game.BUILD_DATE

	name_edit.max_length = Config.MAX_NAME_LENGTH
	name_edit.placeholder_text = Config.default_name
	name_edit.text = Config.player_name
	name_edit.text_changed.connect(Config.set_player_name)
	name_edit.text_submitted.connect(func(_text: String): name_edit.release_focus())
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		name_edit.editing_toggled.connect(_on_name_editing_toggled)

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
	online_button.pressed.connect(Game.go_to_online_menu)
	quit_button.pressed.connect(_on_quit_pressed)

	if OS.has_feature("web"):
		quit_button.visible = false
	Gamepad.focus(get_pad_focus())


## Called by Gamepad
func get_pad_focus() -> Control:
	return tournament_button


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_action_pressed("ui_cancel") and name_edit.is_editing():
		name_edit.unedit()


## Only runs while typing with an on-screen keyboard, stops the typing when it is dismissed
func _process(_delta: float) -> void:
	if DisplayServer.virtual_keyboard_get_height() > 0:
		_keyboard_was_open = true
	elif _keyboard_was_open:
		name_edit.release_focus()


func _on_name_editing_toggled(is_typing: bool) -> void:
	_keyboard_was_open = false
	set_process(is_typing)
	_move_menu_for_typing(is_typing)


func _move_menu_for_typing(is_typing: bool) -> void:
	var target_y: float = 0.0
	if is_typing:
		var name_y: float = name_edit.global_position.y - menu_container.global_position.y
		target_y = minf(0.0, NAME_TYPING_Y - name_y)
	if _menu_tween:
		_menu_tween.kill()
	_menu_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_menu_tween.tween_property(menu_container, "position:y", target_y, 0.2)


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
