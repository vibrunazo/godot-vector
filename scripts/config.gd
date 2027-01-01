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
## Highest frame rate the game runs at on mobile, 0 means no limit. Not used on desktop
var mobile_max_fps: int = DEFAULT_MOBILE_FPS
## Whether to show the races on a TV, on a second display or in the Vector TV app
var tv_map: bool = false
## Race server typed by the player, empty for the default one
var online_address: String = ""
## Tells the race server who this is, so a player can come back to a race after losing the connection
var online_token: String = ""
var is_mobile: bool = OS.has_feature("mobile")

const SAVE_PATH := "user://config.cfg"
## default used before 1.15, may still be in saved configs
const OLD_DEFAULT_NAME := "Player"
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
	return cleaned if cleaned else default_name

## changes the mobile frame rate limit and saves it, unknown values go back to default
func set_mobile_max_fps(new_fps: int) -> void:
	mobile_max_fps = clean_fps(new_fps)
	apply_max_fps()
	save_config()

func clean_fps(new_fps: int) -> int:
	return new_fps if new_fps in MOBILE_FPS_OPTIONS else DEFAULT_MOBILE_FPS

## turns the map on the TV on or off and saves it
func set_tv_map(is_enabled: bool) -> void:
	tv_map = is_enabled
	TvScreen.update_enabled()
	save_config()

func set_online_address(address: String) -> void:
	online_address = address.strip_edges()
	save_config()

func apply_max_fps() -> void:
	if is_mobile: Engine.max_fps = mobile_max_fps

func save_config() -> void:
	var file := ConfigFile.new()
	file.set_value("player", "name", player_name)
	file.set_value("player", "default_name", default_name)
	file.set_value("video", "mobile_max_fps", mobile_max_fps)
	file.set_value("video", "tv_map", tv_map)
	file.set_value("online", "address", online_address)
	file.set_value("online", "token", online_token)
	var error := file.save(SAVE_PATH)
	if error: push_warning('could not save config: %s' % error_string(error))

func load_config() -> void:
	var file := ConfigFile.new()
	file.load(SAVE_PATH) # a missing file just means there is nothing saved yet
	mobile_max_fps = clean_fps(int(file.get_value("video", "mobile_max_fps", DEFAULT_MOBILE_FPS)))
	tv_map = bool(file.get_value("video", "tv_map", false))
	online_address = str(file.get_value("online", "address", ""))
	online_token = str(file.get_value("online", "token", ""))
	var is_new_token: bool = online_token.length() != 32
	if is_new_token:
		online_token = Crypto.new().generate_random_bytes(16).hex_encode()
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
	if is_new_default or is_new_token:
		save_config()

