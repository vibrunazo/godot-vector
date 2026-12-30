## TvScreen autoload shows the whole track on a TV during races, while the phone keeps the normal view.
## Works when Android gives the game a second display, by casting the screen or with a cable.
extends Node

signal status_changed

const CHECK_INTERVAL: float = 1.0
## keeps the TV window through the scene change of a restart or the next race
const CLOSE_DELAY: float = 1.0

## short text about what the TV is doing, for the settings button
var status: String = "":
	set(value):
		if value != status:
			status = value
			print('tv map: %s' % value)
			status_changed.emit()

var _display: AndroidSecondDisplay
var _map: TvMap
var _race: RaceGame
var _is_opening: bool = false
var _check_time: float = 0.0
var _idle_time: float = 0.0
var _last_displays: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(is_supported())
	if is_supported():
		_display = AndroidSecondDisplay.new()
		RenderingServer.frame_pre_draw.connect(_on_frame_pre_draw)
		_check_display()


func is_supported() -> bool:
	return AndroidSecondDisplay.is_supported()


## Called by the Map when a race begins
func start_race(race: RaceGame) -> void:
	_race = race
	_idle_time = 0.0
	_check_time = 0.0
	if _map:
		_map.setup(race)


## Called by the Map when its race is removed
func end_race(race: RaceGame) -> void:
	if _race == race:
		_race = null
		if _map:
			_map.clear()


func set_enabled(is_enabled: bool) -> void:
	Config.set_tv_map(is_enabled)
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
	if displays != _last_displays:
		_last_displays = displays
		_display.error = ""
		print('displays: %s' % displays)
	if not Config.tv_map:
		status = "OFF"
		return
	var tv: JavaObject = _display.find_display()
	if not tv:
		status = "NO TV FOUND"
	elif _display.error:
		# don't try again until the displays change or the setting is toggled
		status = _display.error
	elif not _race:
		status = "READY"
	else:
		status = "CONNECTING"
		_is_opening = true
		_display.open(tv)


func _finish_opening() -> void:
	_is_opening = false
	if not _display.finish_open():
		status = _display.error
		return
	_map = TvMap.new()
	_map.size = _display.size
	add_child(_map)
	if _race:
		_map.setup(_race)
	status = "ON"


func _close() -> void:
	_display.close()
	if _map:
		_map.queue_free()
		_map = null
	status = "READY"


## Shows the TV frame drawn last time. Done before the phone's frame begins, so neither is interrupted
func _on_frame_pre_draw() -> void:
	if not _map or not _display.is_open:
		return
	var texture := RenderingServer.viewport_get_texture(_map.get_viewport_rid())
	var texture_id := RenderingServer.texture_get_native_handle(texture)
	if texture_id and not _display.present(texture_id, _map.size):
		_close()
