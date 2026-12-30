class_name TvMap
extends SubViewport

## The picture shown on the TV: the whole track from above with every car, and the standings on top.
## Looks at the same world as the phone through its own camera.

const BAR_HEIGHT: float = 110.0
const MARGIN: float = 16.0
const RING_RADIUS: float = 20.0
const NAME_SIZE: int = 28
const THEME: Theme = preload("res://res/theme/my_theme.tres")

var game: RaceGame
var _camera := Camera2D.new()
var _markers := Control.new()
var _bar := HBoxContainer.new()
var _title := Label.new()
var _labels: Dictionary = {}


func _init() -> void:
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	process_mode = Node.PROCESS_MODE_ALWAYS
	gui_disable_input = true
	# the TV is never touched, and the cars' Area2Ds don't use the mouse
	physics_object_picking = false


func _ready() -> void:
	world_2d = get_tree().root.world_2d
	add_child(_camera)
	_camera.make_current()

	var layer := CanvasLayer.new()
	add_child(layer)
	_markers.set_anchors_preset(Control.PRESET_FULL_RECT)
	_markers.theme = THEME
	_markers.draw.connect(_draw_markers)
	layer.add_child(_markers)

	var background := ColorRect.new()
	background.color = Color(0.06, 0.10, 0.14, 0.9)
	background.size = Vector2(size.x, BAR_HEIGHT)
	layer.add_child(background)
	_bar.theme = THEME
	_bar.position = Vector2(MARGIN * 2.0, 0)
	_bar.size = Vector2(size.x - MARGIN * 4.0, BAR_HEIGHT)
	_bar.add_theme_constant_override("separation", 48)
	layer.add_child(_bar)
	_title.add_theme_font_size_override("font_size", 44)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.size_flags_vertical = Control.SIZE_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.clip_text = true
	_bar.add_child(_title)


func setup(new_game: RaceGame) -> void:
	clear()
	game = new_game
	_title.text = str(Game.get_current_level()["name"]).to_upper()
	for car in game.cars:
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 40)
		label.add_theme_color_override("font_color", car.color.lightened(0.3))
		label.size_flags_vertical = Control.SIZE_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_bar.add_child(label)
		_labels[car] = label
	_fit_track()


func clear() -> void:
	game = null
	for label: Label in _labels.values():
		label.queue_free()
	_labels.clear()


func _fit_track() -> void:
	var bounds := game.track.get_road_bounds()
	var area := Rect2(MARGIN, BAR_HEIGHT + MARGIN, size.x - MARGIN * 2.0, size.y - BAR_HEIGHT - MARGIN * 2.0)
	var fit: float = minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y)
	_camera.zoom = Vector2(fit, fit)
	_camera.position = bounds.get_center() - (area.get_center() - Vector2(size) * 0.5) / fit


func _process(_delta: float) -> void:
	if not game:
		return
	for car: Car in _labels:
		var label: Label = _labels[car]
		var progress: String = "FINISHED" if car.is_finished else "%d/%d" % [clampi(car.laps, 0, game.track.max_laps), game.track.max_laps]
		label.text = "%d. %s  %s" % [game.find_car_position(car), car.pilot_name, progress]
		_bar.move_child(label, clampi(car.race_pos, 1, _labels.size()))
	_markers.queue_redraw()


## Cars are only a few pixels wide at this zoom, so a ring and a name make them easy to find
func _draw_markers() -> void:
	if not game:
		return
	var font: Font = _markers.get_theme_default_font()
	var names: Array[Rect2] = []
	# The player goes first, so it is the one that keeps its name when cars are close together
	for i in range(game.cars.size() - 1, -1, -1):
		var car: Car = game.cars[i]
		var pos: Vector2 = canvas_transform * car.global_position
		var ring_color: Color = car.color.lightened(0.3)
		_markers.draw_arc(pos, RING_RADIUS, 0, TAU, 32, Color(0, 0, 0, 0.8), 8.0, true)
		_markers.draw_arc(pos, RING_RADIUS, 0, TAU, 32, ring_color, 4.0, true)
		var name_size: Vector2 = font.get_string_size(car.pilot_name, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE)
		var name_pos := pos + Vector2(-name_size.x * 0.5, -RING_RADIUS - 8.0)
		var name_rect := Rect2(name_pos - Vector2(0, name_size.y), name_size)
		if names.any(func(other: Rect2) -> bool: return other.intersects(name_rect)):
			continue
		names.append(name_rect)
		_markers.draw_string_outline(font, name_pos, car.pilot_name, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, 8, Color(0, 0, 0, 0.9))
		_markers.draw_string(font, name_pos, car.pilot_name, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, ring_color)
