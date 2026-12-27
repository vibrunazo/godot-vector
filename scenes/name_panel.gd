## Shown before the race starts so the player can choose their pilot name
class_name NamePanel
extends Control

signal confirmed(pilot_name: String)

@onready var name_edit: LineEdit = %NameEdit
@onready var button_start: Button = %ButtonStart

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	name_edit.max_length = Config.MAX_NAME_LENGTH
	name_edit.text = Config.player_name
	name_edit.placeholder_text = Config.DEFAULT_NAME
	name_edit.text_submitted.connect(func(_text: String): confirm())
	button_start.pressed.connect(confirm)
	# on touch devices focusing would pop the keyboard up before the player asked for it
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		name_edit.grab_focus()
		name_edit.caret_column = name_edit.text.length()

func confirm() -> void:
	if not visible: return
	hide()
	confirmed.emit(name_edit.text)
