## TvScreen autoload shows the TV map on a second display of this device: a cast like Smart View, or a cable.
## Nothing is installed on the TV then. Without a second display, TvLink looks for the Vector TV app instead.
extends Node

const CHECK_INTERVAL: float = 1.0
## keeps the TV window through the scene change of a restart or the next race
const CLOSE_DELAY: float = 1.0
const TV_MAP_SCENE: String = "res://scenes/tv_map.tscn"

var _display: AndroidSecondDisplay
var _viewport: SubViewport
var _map: TvMap
var _race: RaceGame
var _has_display: bool = false
var _is_opening: bool = false
var _check_time: float = 0.0
var _idle_time: float = 0.0
var _state_time: float = 0.0
var _last_displays: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(AndroidSecondDisplay.is_supported())
	if AndroidSecondDisplay.is_supported():
		_display = AndroidSecondDisplay.new()
		RenderingServer.frame_pre_draw.connect(_on_frame_pre_draw)


## Called by the Map when a race begins
func start_race(race: RaceGame) -> void:
	_race = race
	_check_time = 0.0


## Called by the Map when its race is removed
func end_race(race: RaceGame) -> void:
	if _race == race:
		_race = null


## Applies the TV MAP setting. The Vector TV app is only searched when there is no second display
func update_enabled() -> void:
	TvLink.set_enabled(Config.tv_map and not _has_display)
	if _display:
		_display.error = ""
	_check_time = 0.0


func _process(delta: float) -> void:
	if _display.is_busy:
		return
	if _is_opening:
		_finish_opening()
		return
	_idle_time = 0.0 if _race else _idle_time + delta
	if _display.is_open and (not Config.tv_map or _idle_time > CLOSE_DELAY):
		_close()
		return
	_state_time -= delta
	if _map and _race and _state_time <= 0.0:
		_state_time = TvLink.SEND_INTERVAL
		_map.apply_state(TvLink.get_state(_race))
	_check_time -= delta
	if _check_time <= 0.0:
		_check_time = CHECK_INTERVAL
		_check_display()


func _check_display() -> void:
	if _display.is_open:
		if not _display.is_showing():
			_close()
		return
	var displays := _display.describe_displays()
	var tv: JavaObject = _display.find_display()
	if displays != _last_displays:
		_last_displays = displays
		print('displays: %s' % displays)
		_has_display = tv != null
		update_enabled()
	if not Config.tv_map or not tv:
		return
	if _display.error:
		# don't try again until the displays change or the setting is toggled
		TvLink.status = _display.error
	elif not _race:
		TvLink.status = "SCREEN READY"
	else:
		TvLink.status = "CONNECTING"
		_is_opening = true
		_display.open(tv)


func _finish_opening() -> void:
	_is_opening = false
	if not _display.finish_open():
		TvLink.status = _display.error
		return
	_viewport = SubViewport.new()
	_viewport.size = _display.size
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.gui_disable_input = true
	_viewport.physics_object_picking = false
	_map = (load(TV_MAP_SCENE) as PackedScene).instantiate()
	_map.is_second_display = true
	_viewport.add_child(_map)
	add_child(_viewport)
	TvLink.status = "ON SCREEN"


func _close() -> void:
	_display.close()
	if _viewport:
		_viewport.queue_free()
	_viewport = null
	_map = null
	_check_time = 0.0


## Shows the TV frame drawn last time. Done before the phone's frame begins, so neither is interrupted
func _on_frame_pre_draw() -> void:
	if not _viewport or not _display.is_open:
		return
	var texture := RenderingServer.viewport_get_texture(_viewport.get_viewport_rid())
	var texture_id := RenderingServer.texture_get_native_handle(texture)
	if texture_id and not _display.present(texture_id, _viewport.size):
		_close()
