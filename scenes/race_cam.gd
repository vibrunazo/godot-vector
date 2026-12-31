extends Camera2D

class_name RaceCam

@export var car: Car
@export var ZOOM_RESET: float = 0.5
## Replaces ZOOM_RESET on mobile, where the same view is physically much smaller
@export var ZOOM_RESET_MOBILE: float = 0.85
@export var ZOOM_FOCUS: float = 1.0
@export var ZOOM_MIN: float = 0.15
@export var ZOOM_MAX: float = 2.0


signal finished_pos_tween
signal manual_camera_moved

var zoom_target: float = 1.0
var cam_modified: bool = false
var zoom_tween: Tween
var pos_tween: Tween
var is_focused: bool = false

const DRAG_PAN_THRESHOLD: float = 16.0

var _touches: Dictionary = {}
var _pinch_ids: Array[int] = []
var _prev_pinch_dist: float = 0.0
var _prev_pinch_mid: Vector2 = Vector2.ZERO
var is_pinching: bool = false

var _pan_id: int = -1
var _pan_start_pos: Vector2 = Vector2.ZERO
var _pan_prev_pos: Vector2 = Vector2.ZERO
var is_panning: bool = false


func _ready() -> void:
	if Config.is_mobile:
		ZOOM_RESET = ZOOM_RESET_MOBILE
		zoom = Vector2(ZOOM_RESET, ZOOM_RESET)


func _input(event: InputEvent) -> void:
	if get_tree().paused or (not GameState.is_ready and not GameState.is_replaying):
		if not _touches.is_empty() or is_pinching or is_panning:
			_touches.clear()
			_pinch_ids.clear()
			is_pinching = false
			is_panning = false
			_pan_id = -1
		return
	if event is InputEventScreenTouch:
		_handle_screen_touch(event)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event)
	elif event is InputEventMagnifyGesture:
		_apply_zoom_at(zoom.x * event.factor, event.position)
	elif event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_apply_zoom_at(zoom.x * 1.1, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_apply_zoom_at(zoom.x / 1.1, event.position)


func _is_point_on_ui_control(screen_pos: Vector2) -> bool:
	var root := get_tree().current_scene
	if not root:
		return false
	return _has_interactive_ui_at(root, screen_pos)


func _has_interactive_ui_at(node: Node, screen_pos: Vector2) -> bool:
	if (node is BaseButton or node is Range) and node.is_visible_in_tree():
		if node.get_global_rect().has_point(screen_pos):
			return true
	for child in node.get_children():
		if _has_interactive_ui_at(child, screen_pos):
			return true
	return false


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		if _is_point_on_ui_control(event.position):
			return
		_touches[event.index] = event.position
	else:
		_touches.erase(event.index)

	if _touches.size() >= 2:
		is_panning = false
		_pan_id = -1
		if not is_pinching or not _touches.has(_pinch_ids[0]) or not _touches.has(_pinch_ids[1]):
			_begin_pinch()
	elif _touches.size() == 1:
		var was_pinching := is_pinching
		is_pinching = false
		_pinch_ids.clear()
		_prev_pinch_dist = 0.0
		var remaining_id: int = int(_touches.keys()[0])
		var remaining_pos: Vector2 = _touches[remaining_id]
		if _pan_id != remaining_id:
			_pan_id = remaining_id
			_pan_start_pos = remaining_pos
			_pan_prev_pos = remaining_pos
			is_panning = was_pinching
	else:
		is_pinching = false
		_pinch_ids.clear()
		_prev_pinch_dist = 0.0
		is_panning = false
		_pan_id = -1


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if not _touches.has(event.index):
		return
	_touches[event.index] = event.position

	if is_pinching and _pinch_ids.size() >= 2:
		if not _touches.has(_pinch_ids[0]) or not _touches.has(_pinch_ids[1]):
			return
		var p0: Vector2 = _touches[_pinch_ids[0]]
		var p1: Vector2 = _touches[_pinch_ids[1]]
		var new_dist := p0.distance_to(p1)
		var new_mid := (p0 + p1) * 0.5

		if _prev_pinch_dist > 10.0 and new_dist > 10.0:
			var old_zoom := zoom.x
			var new_zoom := clampf(old_zoom * (new_dist / _prev_pinch_dist), ZOOM_MIN, ZOOM_MAX)
			var vp_half := get_viewport_rect().size * 0.5
			position = position + (_prev_pinch_mid - vp_half) / old_zoom - (new_mid - vp_half) / new_zoom
			zoom = Vector2(new_zoom, new_zoom)
			reset_smoothing()
			cam_modified = true
			is_focused = false
			manual_camera_moved.emit()

		_prev_pinch_dist = new_dist
		_prev_pinch_mid = new_mid
		return

	# Single-finger drag to pan the camera 1:1 with finger motion
	if _touches.size() == 1 and event.index == _pan_id:
		if not is_panning:
			if event.position.distance_to(_pan_start_pos) <= DRAG_PAN_THRESHOLD:
				return
			is_panning = true
			cam_modified = true
			is_focused = false
			_stop_tweens()
			position = get_screen_center_position()
			reset_smoothing()
			var start_delta: Vector2 = event.position - _pan_start_pos
			var excess: float = start_delta.length() - DRAG_PAN_THRESHOLD
			if excess > 0.0:
				position -= (start_delta.normalized() * excess) / zoom.x
				reset_smoothing()
			_pan_prev_pos = event.position
			manual_camera_moved.emit()
			return
		var delta: Vector2 = event.position - _pan_prev_pos
		if delta.length_squared() > 0.0:
			position -= delta / zoom.x
			reset_smoothing()
			cam_modified = true
			is_focused = false
			manual_camera_moved.emit()
		_pan_prev_pos = event.position


func _begin_pinch() -> void:
	var keys := _touches.keys()
	keys.sort()
	_pinch_ids = [int(keys[0]), int(keys[1])]
	var p0: Vector2 = _touches[_pinch_ids[0]]
	var p1: Vector2 = _touches[_pinch_ids[1]]
	_prev_pinch_dist = p0.distance_to(p1)
	_prev_pinch_mid = (p0 + p1) * 0.5
	is_pinching = true
	cam_modified = true
	is_focused = false
	_stop_tweens()
	position = get_screen_center_position()
	reset_smoothing()
	manual_camera_moved.emit()


func _apply_zoom_at(target_zoom: float, screen_pos: Vector2) -> void:
	var old_zoom := zoom.x
	var new_zoom := clampf(target_zoom, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(old_zoom, new_zoom):
		return
	_stop_tweens()
	var vp_half := get_viewport_rect().size * 0.5
	var cam_center := get_screen_center_position()
	var offset := screen_pos - vp_half
	position = cam_center + offset / old_zoom - offset / new_zoom
	zoom = Vector2(new_zoom, new_zoom)
	reset_smoothing()
	cam_modified = true
	is_focused = false
	manual_camera_moved.emit()


## Frames the entire circuit cleanly on screen (leaves extra bottom room for the Replay dock).
func fit_track_overview(track: Track) -> void:
	_stop_tweens()
	cam_modified = true
	is_focused = false
	if not track or not track.tilemap:
		return
	var road := track.get_road_bounds()
	if not road.has_area():
		return
	var pad_x := 380.0
	var pad_top := 300.0
	var pad_bot := 700.0
	var bounds := Rect2(
		road.position - Vector2(pad_x, pad_top),
		road.size + Vector2(pad_x * 2.0, pad_top + pad_bot)
	)
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1920.0, 1080.0)
	var z := clampf(minf(vp.x / bounds.size.x, vp.y / bounds.size.y), ZOOM_MIN, 0.85)
	zoom = Vector2(z, z)
	position = bounds.get_center()
	reset_smoothing()


func follow_replay_target(target_pos: Vector2, delta: float, instant: bool = false) -> void:
	_stop_tweens()
	var desired_zoom := Vector2(0.7, 0.7)
	if instant:
		zoom = desired_zoom
		position = target_pos
		reset_smoothing()
	else:
		zoom = zoom.lerp(desired_zoom, minf(1.0, delta * 5.0))
		position = position.lerp(target_pos, minf(1.0, delta * 6.0))
		reset_smoothing()


func _stop_tweens() -> void:
	if zoom_tween:
		zoom_tween.kill()
		zoom_tween = null
	if pos_tween:
		pos_tween.kill()
		pos_tween = null


func change_car(newcar: Car):
	car = newcar
	is_focused = false
	var is_following := (Config.follow_mode == Config.FOLLOW.ALL) \
	or (Config.follow_mode == Config.FOLLOW.LOCAL and car.control_type == car.Controller.LOCAL)
	if is_following and not is_pinching and not is_panning:
		start_pos_tween()
	if car.control_type == car.Controller.LOCAL and Config.auto_focus:
		if is_following:
			await finished_pos_tween
		focus_player()

## Tweens cam position to center on the current turn's car
func start_pos_tween():
	if pos_tween: pos_tween.kill()
	pos_tween = create_tween().set_trans(Tween.TRANS_LINEAR)
	await pos_tween.tween_property(self, "position", car.position, 0.4).finished
	finished_pos_tween.emit()

## Called by RaceGame when player makes an input and car starts moving
func on_car_started_move():
	if Config.follow_mode == Config.FOLLOW.NONE: return
	if cam_modified: return
	focus_out()

## Focus camera on player car by zooming in to appropriate level to receive click input
## A car can only receive click inputs if it's focused, else it will force focus when clicked
func focus_player():
	var value = ZOOM_FOCUS
	cam_modified = false
	if zoom_tween: zoom_tween.kill()
	zoom_tween = create_tween().set_trans(Tween.TRANS_CUBIC)
	start_pos_tween()
	await zoom_tween.tween_property(self, "zoom", Vector2(value, value), 0.5).finished
	if cam_modified == false:
		is_focused = true

func focus_out():
	is_focused = false
	if zoom_tween: zoom_tween.kill()
	zoom_tween = create_tween().set_trans(Tween.TRANS_CUBIC)
	zoom_tween.tween_property(self, "zoom", Vector2(ZOOM_RESET, ZOOM_RESET), 0.5)
	
func zoom_in():
	_stop_tweens()
	cam_modified = true
	is_focused = false
	var z: = minf(zoom.x + 0.05, ZOOM_MAX)
	zoom = Vector2(z, z)

func zoom_out():
	_stop_tweens()
	cam_modified = true
	is_focused = false
	var z: = maxf(zoom.x - 0.05, ZOOM_MIN)
	zoom = Vector2(z, z)

func zoom_reset():
	_stop_tweens()
	is_focused = false
	cam_modified = false
	start_pos_tween()
	zoom = Vector2(ZOOM_RESET, ZOOM_RESET)

## Pans by a distance in screen pixels right away, used by controllers
func pan_screen(screen_delta: Vector2) -> void:
	_stop_tweens()
	position = get_screen_center_position() + screen_delta / zoom.x
	reset_smoothing()
	cam_modified = true
	is_focused = false
	manual_camera_moved.emit()

## Zooms around the middle of the screen
func zoom_center(factor: float) -> void:
	_apply_zoom_at(zoom.x * factor, get_viewport_rect().size * 0.5)

func pan(v: Vector2):
	position += v
