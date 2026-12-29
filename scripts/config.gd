## Config autoload holds global variables the user can change 
## and that will be saved and loaded from disk
extends Node

## Whether cam should center on cars at the start of each turn
var follow_mode: FOLLOW = FOLLOW.LOCAL
## If cam should auto focus on local controlled cars at the start of each turn. 
## When true it is also required to have focus to be able to click to input
var auto_focus: bool = false
## Name of the local player's pilot
var player_name: String = ""
## Random mathematician used while the player has no name of their own, saved so it stays the same
var default_name: String = ""

const SAVE_PATH := "user://config.cfg"
## default used before 1.15, may still be in saved configs
const OLD_DEFAULT_NAME := "Player"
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
	return cleaned if cleaned else default_name

func save_config() -> void:
	var file := ConfigFile.new()
	file.set_value("player", "name", player_name)
	file.set_value("player", "default_name", default_name)
	var error := file.save(SAVE_PATH)
	if error: push_warning('could not save config: %s' % error_string(error))

func load_config() -> void:
	var file := ConfigFile.new()
	file.load(SAVE_PATH) # a missing file just means there is nothing saved yet
	var saved_name: String = str(file.get_value("player", "name", ""))
	if saved_name == OLD_DEFAULT_NAME:
		saved_name = ""
	default_name = str(file.get_value("player", "default_name", ""))
	var is_new_default: bool = default_name.is_empty()
	if is_new_default:
		# don't take the name of a rival from a tournament in progress
		var rivals: Array[String] = []
		for rival in Game.tournament_pilots.values():
			rivals.append(str(rival))
		default_name = PilotNames.pick(1, rivals)[0]
	player_name = clean_name(saved_name)
	if is_new_default:
		save_config()

