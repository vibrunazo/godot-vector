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
## Highest frame rate the game runs at on mobile, 0 means no limit. Not used on desktop
var mobile_max_fps: int = DEFAULT_MOBILE_FPS
var is_mobile: bool = OS.has_feature("mobile")

const SAVE_PATH := "user://config.cfg"
const DEFAULT_NAME := "Player"
const MAX_NAME_LENGTH := 16
const DEFAULT_MOBILE_FPS := 60
const MOBILE_FPS_OPTIONS: Array[int] = [60, 90, 120, 0]

enum FOLLOW {
	NONE, # cam won't follow any car
	LOCAL, # cam follow local players only
	ALL, # cam follows all cars
}

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	load_config()
	apply_max_fps()

## changes the player's pilot name and saves it, empty names go back to default
func set_player_name(new_name: String) -> void:
	player_name = clean_name(new_name)
	save_config()

func clean_name(new_name: String) -> String:
	var cleaned := new_name.strip_edges().left(MAX_NAME_LENGTH)
	return cleaned if cleaned else DEFAULT_NAME

## changes the mobile frame rate limit and saves it, unknown values go back to default
func set_mobile_max_fps(new_fps: int) -> void:
	mobile_max_fps = clean_fps(new_fps)
	apply_max_fps()
	save_config()

func clean_fps(new_fps: int) -> int:
	return new_fps if new_fps in MOBILE_FPS_OPTIONS else DEFAULT_MOBILE_FPS

func apply_max_fps() -> void:
	if is_mobile: Engine.max_fps = mobile_max_fps

func save_config() -> void:
	var file := ConfigFile.new()
	file.set_value("player", "name", player_name)
	file.set_value("video", "mobile_max_fps", mobile_max_fps)
	var error := file.save(SAVE_PATH)
	if error: push_warning('could not save config: %s' % error_string(error))

func load_config() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH): return
	player_name = clean_name(str(file.get_value("player", "name", DEFAULT_NAME)))
	mobile_max_fps = clean_fps(int(file.get_value("video", "mobile_max_fps", DEFAULT_MOBILE_FPS)))

