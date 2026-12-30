class_name Track
extends Node2D


@export var max_laps: int = 2
@export var start_grid_pos: Vector2i = Vector2i(35, 25)

@onready var tilemap: TileMap = %TileMap
var length: float = 0
@onready var path: Path2D = $Path2D
var checkpoints: Array[Checkpoint] = []
var baked_length: float = 0.0


func _ready():
	baked_length = path.curve.get_baked_length()
	length = baked_length * 10.0
	_register_checkpoints()


func _register_checkpoints() -> void:
	checkpoints.clear()
	var cp_root := get_node_or_null("Checkpoints")
	if not cp_root:
		return
	for child in cp_root.get_children():
		if child is Checkpoint:
			checkpoints.append(child)
	checkpoints.sort_custom(func(a: Checkpoint, b: Checkpoint): return a.order_index < b.order_index)


## Returns the area covered by the road tiles, without the grass around them
func get_road_bounds() -> Rect2:
	var tile_size: float = 640.0
	var bounds := Rect2()
	for cell in tilemap.get_used_cells(0):
		if tilemap.get_cell_atlas_coords(0, cell) == Vector2i(0, 3):
			continue
		var tile := Rect2(Vector2(cell) * tile_size, Vector2.ONE * tile_size)
		bounds = bounds.merge(tile) if bounds.has_area() else tile
	return bounds


func get_checkpoint_count() -> int:
	return checkpoints.size()


## Returns the car's offset along Path2D. On tracks with self-intersections (checkpoints),
## searches only within the car's active checkpoint segment so the crossing never confuses
## AI pathing or leaderboard position.
func get_car_lap_offset(car: Node2D) -> float:
	var local_pt := car.global_position - path.global_position
	if checkpoints.is_empty():
		return path.curve.get_closest_offset(local_pt)

	var cp_idx: int = car.next_checkpoint if "next_checkpoint" in car else 0
	var seg_start: float = 0.0
	var seg_end: float = baked_length
	if cp_idx > 0 and cp_idx - 1 < checkpoints.size():
		seg_start = checkpoints[cp_idx - 1].curve_offset
	if cp_idx < checkpoints.size():
		seg_end = checkpoints[cp_idx].curve_offset

	var pad := 480.0
	var win_start := maxf(0.0, seg_start - pad)
	var win_end := minf(baked_length, seg_end + pad)
	if win_end <= win_start:
		return path.curve.get_closest_offset(local_pt)

	var best_off := win_start
	var best_d2 := INF
	var step := 64.0
	var off := win_start
	while off <= win_end:
		var sample_pt := path.curve.sample_baked(off)
		var d2 := sample_pt.distance_squared_to(local_pt)
		if d2 < best_d2:
			best_d2 = d2
			best_off = off
		off += step
	# Refine locally around best_off
	var refine_start := maxf(win_start, best_off - step)
	var refine_end := minf(win_end, best_off + step)
	off = refine_start
	while off <= refine_end:
		var sample_pt := path.curve.sample_baked(off)
		var d2 := sample_pt.distance_squared_to(local_pt)
		if d2 < best_d2:
			best_d2 = d2
			best_off = off
		off += 12.0
	return best_off


## Returns the index of the next control point in the path curve ahead of the car.
## Uses cumulative point offsets so self-intersecting Figure-8 paths never jump segments.
func find_next_hint(car: Node2D, ahead: float = 0.0) -> int:
	var lap_offset: float = get_car_lap_offset(car) + ahead
	var count := path.curve.get_point_count()
	var next_i: int = 1
	var cum_off := 0.0
	for i in range(1, count - 1):
		var prev_pt := path.curve.get_point_position(i - 1)
		var pt := path.curve.get_point_position(i)
		cum_off += prev_pt.distance_to(pt)
		if cum_off > lap_offset:
			next_i = i
			break
	return next_i


## Returns the global position of the hint with given index
func get_loc_of_hint(i: int) -> Vector2:
	return path.curve.get_point_position(i) + path.global_position


## Returns the global position of the point ahead of given index by this percentage
func sample_point_ahead(i: int, ahead: float) -> Vector2:
	return path.curve.sample(i, ahead) + path.global_position
