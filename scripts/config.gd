## Config autoload holds global variables the user can change 
## and that will be saved and loaded from disk
extends Node

## Whether cam should center on cars at the start of each turn
var follow_mode: FOLLOW = FOLLOW.LOCAL
## If cam should auto focus on local controlled cars at the start of each turn. 
## When true it is also required to have focus to be able to click to input
var auto_focus: bool = false
## Name of the local player's pilot
var player_name: String = DEFAULT_NAME

const SAVE_PATH := "user://config.cfg"
const DEFAULT_NAME := "Player"
const MAX_NAME_LENGTH := 16

enum FOLLOW {
	NONE, # cam won't follow any car
	LOCAL, # cam follow local players only
	ALL, # cam follows all cars
}

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	load_config()

## changes the player's pilot name and saves it, empty names go back to default
func set_player_name(new_name: String) -> void:
	player_name = clean_name(new_name)
	save_config()

func clean_name(new_name: String) -> String:
	var cleaned := new_name.strip_edges().left(MAX_NAME_LENGTH)
	return cleaned if cleaned else DEFAULT_NAME

func save_config() -> void:
	var file := ConfigFile.new()
	file.set_value("player", "name", player_name)
	var error := file.save(SAVE_PATH)
	if error: push_warning('could not save config: %s' % error_string(error))

func load_config() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH): return
	player_name = clean_name(str(file.get_value("player", "name", DEFAULT_NAME)))

