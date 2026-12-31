## Connects to the race server and shows its lobby: who is there, the track and the start button of the host
extends Control

const GREEN := Color(0.26, 0.90, 0.60)
const BLUE := Color(0.35, 0.54, 0.86)
const GOLD := Color(1.0, 0.90, 0.32)

@onready var back_button: Button = %BackButton
@onready var address_edit: LineEdit = %AddressEdit
@onready var connect_button: Button = %ConnectButton
@onready var status_label: Label = %StatusLabel
@onready var lobby_box: Control = %LobbyBox
@onready var pilots_box: VBoxContainer = %PilotsBox
@onready var track_label: Label = %TrackLabel
@onready var track_hint_label: Label = %TrackHintLabel
@onready var preview: TrackPreview = %Preview
@onready var previous_button: Button = %PreviousButton
@onready var next_button: Button = %NextButton
@onready var bots_button: Button = %BotsButton
@onready var start_button: Button = %StartButton


func _ready() -> void:
	address_edit.placeholder_text = Online.get_default_address() if Online.get_default_address() else "name.example.ts.net:8443"
	address_edit.text = Config.online_address
	address_edit.text_submitted.connect(func(_text: String): _connect_to_server())
	back_button.pressed.connect(Game.go_to_main_menu)
	connect_button.pressed.connect(_connect_to_server)
	previous_button.pressed.connect(_change_track.bind(-1))
	next_button.pressed.connect(_change_track.bind(1))
	bots_button.pressed.connect(func(): Online.send(["bots", not Online.lobby.get("bots", true)]))
	start_button.pressed.connect(func(): Online.send(["start"]))
	Online.changed.connect(_update)
	if Online.state == Online.State.OFFLINE and Online.status.is_empty() and _get_address():
		Online.join(_get_address())
	_update()
	Gamepad.focus(get_pad_focus())


## Called by Gamepad
func get_pad_focus() -> Control:
	if lobby_box.visible and not start_button.disabled:
		return start_button
	return connect_button if connect_button.visible else back_button


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.go_to_main_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		Game.go_to_main_menu()


func _get_address() -> String:
	return Config.online_address if Config.online_address else Online.get_default_address()


func _connect_to_server() -> void:
	address_edit.release_focus()
	Config.set_online_address(address_edit.text)
	Online.join(_get_address())


func _change_track(step: int) -> void:
	Online.send(["level", posmod(int(Online.lobby["level"]) + step, Game.LEVELS.size())])


func _update() -> void:
	var is_joined: bool = Online.state == Online.State.JOINED and not Online.lobby.is_empty()
	lobby_box.visible = is_joined
	connect_button.visible = Online.state == Online.State.OFFLINE
	address_edit.editable = Online.state == Online.State.OFFLINE
	status_label.text = Online.status
	if not is_joined:
		return

	var lobby := Online.lobby
	var players: Array = lobby["players"]
	var is_host := Online.is_host()
	var is_racing: bool = lobby["is_racing"]
	for child in pilots_box.get_children():
		pilots_box.remove_child(child)
		child.queue_free()
	for i in players.size():
		var text: String = "%d. %s" % [i + 1, players[i]["name"]]
		if i == int(lobby["you"]):
			text += " (YOU)"
		var tag: String = "RACING" if players[i]["is_racing"] else ("HOST" if players[i]["is_host"] else "")
		_add_pilot(text, tag, i < OnlineServer.MAX_RACERS)
	if lobby["bots"]:
		for i in range(players.size(), OnlineServer.MAX_RACERS):
			_add_pilot("%d. BOT" % (i + 1), "", false)

	var level: Dictionary = Game.LEVELS[clampi(int(lobby["level"]), 0, Game.LEVELS.size() - 1)]
	track_label.text = "%02d. %s" % [level["number"], level["name"]]
	track_hint_label.text = "%s  |  %d LAPS" % [level["difficulty"].to_upper(), level["max_laps"]]
	preview.setup(level["preview_points"], level["finish_tile"], level["color"])
	var can_choose := is_host and not is_racing
	previous_button.disabled = not can_choose
	next_button.disabled = not can_choose
	bots_button.disabled = not can_choose
	bots_button.text = "EMPTY SEATS: BOTS" if lobby["bots"] else "EMPTY SEATS: NONE"

	var can_start := can_choose and OnlineServer.can_start(players.size(), lobby["bots"])
	start_button.disabled = not can_start
	if is_racing:
		start_button.text = "RACE IN PROGRESS"
	elif not is_host:
		start_button.text = "WAITING FOR %s TO START" % str(players[0]["name"]).to_upper()
	else:
		start_button.text = "START RACE" if can_start else "WAITING FOR ANOTHER PILOT"


func _add_pilot(text: String, tag: String, is_racer: bool) -> void:
	var row := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.add_theme_font_size_override("font_size", 42)
	name_label.modulate = Color.WHITE if is_racer else Color(1, 1, 1, 0.5)
	row.add_child(name_label)
	var tag_label := Label.new()
	tag_label.text = tag
	tag_label.add_theme_font_size_override("font_size", 32)
	tag_label.add_theme_color_override("font_color", GOLD if tag == "HOST" else GREEN)
	row.add_child(tag_label)
	pilots_box.add_child(row)
