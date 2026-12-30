class_name Minimap
extends Control

## Small live map of the whole track with a dot for every car, in the corner of the race HUD.
## Touches go through it, so it never blocks the grid behind.

const TILE_SIZE: float = 640.0
const ROAD_WIDTH: float = 512.0
const MAX_SIZE := Vector2(420, 250)
const PADDING: float = 14.0
## alpha while the player's move targets are behind the map
const FADED_ALPHA: float = 0.25

## gap to the bottom of the screen, moves above the replay bar during replays
const BOTTOM_GAP: float = 44.0
const REPLAY_BOTTOM_GAP: float = 212.0

var game: RaceGame
var cam: RaceCam
var _road := PackedVector2Array()
var _finish_pos := Vector2.ZERO
var _world_origin := Vector2.ZERO
var _map_scale: float = 1.0


func setup(new_game: RaceGame, new_cam: RaceCam, level: Dictionary) -> void:
	game = new_game
	cam = new_cam
	var points: Array = level["preview_points"]
	var bounds := Rect2(_tile_to_world(points[0]), Vector2.ZERO)
	for p: Vector2 in points:
		bounds = bounds.expand(_tile_to_world(p))
	bounds = bounds.grow(TILE_SIZE * 0.5)

	var avail := MAX_SIZE - Vector2.ONE * PADDING * 2.0
	_map_scale = minf(avail.x / bounds.size.x, avail.y / bounds.size.y)
	_world_origin = bounds.position
	size = bounds.size * _map_scale + Vector2.ONE * PADDING * 2.0
	set_replay_layout(false)

	# Start and end the loop in the middle of a straight, so all corners get a clean joint
	var first: Vector2 = points[0]
	var second: Vector2 = points[1]
	var seam := _world_to_map(_tile_to_world((first + second) * 0.5))
	_road.clear()
	_road.append(seam)
	for i in range(1, points.size() + 1):
		_road.append(_world_to_map(_tile_to_world(points[i % points.size()])))
	_road.append(seam)
	_finish_pos = _world_to_map(_tile_to_world(level["finish_tile"]))


func set_replay_layout(is_replay: bool) -> void:
	var gap: float = REPLAY_BOTTOM_GAP if is_replay else BOTTOM_GAP
	offset_top = -gap - size.y
	offset_bottom = -gap


func _process(delta: float) -> void:
	if not game or not is_visible_in_tree():
		return
	var target_alpha: float = FADED_ALPHA if _covers_player_targets() else 1.0
	modulate.a = move_toward(modulate.a, target_alpha, delta * 4.0)
	queue_redraw()


func _draw() -> void:
	if not game or _road.is_empty():
		return
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.06, 0.10, 0.14, 0.72))

	var road_w: float = ROAD_WIDTH * _map_scale
	draw_polyline(_road, Color(0.62, 0.70, 0.78), road_w + 4.0, true)
	draw_polyline(_road, Color(0.27, 0.27, 0.29), road_w, true)
	var half_line := Vector2(0, road_w * 0.5)
	draw_line(_finish_pos - half_line, _finish_pos + half_line, Color.WHITE, 4.0)

	if cam:
		var view_size: Vector2 = get_viewport_rect().size / cam.zoom
		var view_pos: Vector2 = cam.get_screen_center_position() - view_size * 0.5
		var view_rect := Rect2(_world_to_map(view_pos), view_size * _map_scale)
		draw_rect(view_rect, Color(1, 1, 1, 0.45), false, 2.0)

	# The player is drawn last, over the rivals
	for car in game.cars:
		if car and car.control_type != Car.Controller.LOCAL:
			_draw_car(car, 6.0, Color(0, 0, 0, 0.9))
	for car in game.cars:
		if car and car.control_type == Car.Controller.LOCAL:
			_draw_car(car, 8.0, Color.WHITE)

	draw_rect(rect, Color(0.36, 0.52, 0.78, 0.8), false, 2.0)


func _draw_car(car: Car, radius: float, outline: Color) -> void:
	var pos := _world_to_map(car.global_position)
	draw_circle(pos, radius + 2.5, outline, true, -1.0, true)
	draw_circle(pos, radius, car.color.lightened(0.2), true, -1.0, true)


## True when the dots the player has to tap for the next move are behind the map
func _covers_player_targets() -> bool:
	if game.race_over:
		return false
	var car: Car = game.get_car_this_turn()
	if not car or car.control_type != Car.Controller.LOCAL or not car.is_my_turn or car.is_moving:
		return false
	var to_screen := car.get_canvas_transform()
	var center: Vector2 = car.grid2pix(car.grid_pos + car.svector)
	var reach := Vector2.ONE * car.cell_size * 1.5
	var targets := Rect2(to_screen * (center - reach), reach * 2.0 * to_screen.get_scale())
	return targets.intersects(get_global_rect())


func _tile_to_world(tile: Vector2) -> Vector2:
	return (tile + Vector2(0.5, 0.5)) * TILE_SIZE


func _world_to_map(world: Vector2) -> Vector2:
	return (world - _world_origin) * _map_scale + Vector2.ONE * PADDING
