extends Node2D

class_name Car

signal started_move
signal turn_end
signal registered
signal finished
signal missed_checkpoint
signal crashed
## An online player's own car seems to have crashed, the server has the last word
signal crash_predicted

## REMOTE is an online player on another device
enum Controller {LOCAL, AI, REMOTE}

@export var color: Color = Color(0.9, 0.2, 0.2)
@export var control_type: Controller = Controller.LOCAL
@export var ai: Resource
## name of who is driving, shown in the UI. Set by the RaceGame, node name is the car id
var pilot_name: String = ""
@onready var car_sprite: Sprite2D = %CarSprite
@onready var selection_sprite: Sprite2D = %SelectionSprite
var anim_speed := 0.5
var track: Track
var grid: Grid
var grid_pos := Vector2i(0, 0)
var ini_grid_pos := Vector2i(0, 0)
var cell_size := 64
var next_move := Vector2i(0, 0)
## current speed vector
var svector := Vector2i(0, 0)
var history: Array[Vector2i]
var car_history: Node
var car_shadows: Node
var is_moving: = false
var is_my_turn: = false
var is_registered: = false
var is_crashed: = false
var last_turn_crashed: bool = false
var is_finished: = false
var tween_move: Tween
## The server plays this car's race, this device only shows it. What it hits only matters to predict crashes
var is_server_driven: bool = false
var laps: int = -1
var next_checkpoint: int = 0
# how far I've travelled, to calculate who is ahead
var distance_score: float = 0
# my position in the race, set by the RaceGame each turn
var race_pos: int = 1

# Called when the node enters the scene tree for the first time.
func _ready():
	selection_sprite.modulate = color
	car_sprite.modulate = color
	car_sprite.modulate.v -= 0.05
	if grid:
		cell_size = grid.cell_size
	update_grid_from_pos()
	ini_grid_pos = grid_pos
	register_car_history()
	update_pos_from_grid()
	update_draw()
	#calculate_distance_score()
	setup_ai()
	$CrashCast.add_exception($Area2D)
	$FinishLineCast.add_exception($Area2D)
	is_registered = true
	registered.emit()

func register_car_history():
	car_history = %CarHistory
	car_history.car = self
	car_history.is_shadow = false
	var parent = get_parent()
	var vecs = parent.get_node("%Vectors")
	if vecs: parent = vecs
	car_history.reparent.call_deferred(parent, false)
	car_history.build_dots()
	
	car_shadows = %CarShadows
	car_shadows.car = self
	parent = get_parent().get_node("%VectorsShadows")
	car_shadows.reparent.call_deferred(parent, false)

func setup_ai():
	if control_type == Controller.AI:
		if not ai:
			ai = load("res://res/bot_driver.tres").duplicate()
		ai.setup(self)

## updates history vectors and target dots
func update_draw():
	if car_history:
		car_history.update_vectors()
		car_history.update_dots_at(grid_pos + svector)
	if car_shadows:
		car_shadows.update_vectors()

## my turn begins
## the RaceGame tells the Car when its turn begins, 
## but the Car tells the Game when the turn ends via turn_end signal
func turn_begin():
	is_my_turn = true
	car_history.show_dots()
	$Anim.play("selected")
	%SelectionSprite.visible = true
#	apply_terrain_mod()

func apply_terrain_mod():
	var terrain: int = get_terrain_here()
	if terrain == 1:
		svector.x = 0
		svector.y = 0

# the type of terrain the car is currently standing on
# returns 1 for grass, 0 for road
func get_terrain_here() -> int:
	var tilemap: TileMap
	tilemap = track.tilemap
#	var mouse := tilemap.get_local_mouse_position()
	var local_pos := global_position - tilemap.global_position
	var cell = tilemap.local_to_map(local_pos)
	var data := tilemap.get_cell_tile_data(0, cell)
	if not data:
		return 0
	var is_inside: bool = false
	var count := data.get_collision_polygons_count(0)
	if count == 0: return 0
	for i in range(0, count):
		var poly := data.get_collision_polygon_points(0, i)
		var cell_pos := tilemap.map_to_local(cell) + tilemap.global_position
		var car_r_pos := global_position - cell_pos
		if poly.size() > 2:
			is_inside = Geometry2D.is_point_in_polygon(car_r_pos, poly)
#		print('car %s, i: %d of %d, pos: %s, car_r_pos: %s poly: %s, in: %s' % [name, i, count, cell_pos, car_r_pos, poly, is_inside])
	#	print('cell: %s terrain: %s' % [cell, data.terrain])
		if is_inside: return 1
	return 0
#	return data.terrain
	
func input_move(v: Vector2i) -> bool:
	if is_moving: return false
	if not is_my_turn: return false
	next_move = v
	move()
	return true

func move():
	last_turn_crashed = false
	svector += next_move
	if GameState.is_sped_up and svector != Vector2i.ZERO:
		# During high-speed finish simulation, verify swept crash cast so cars can't tunnel through walls
		$CrashCast.target_position = grid2pix(svector)
		$CrashCast.force_shapecast_update()
		if $CrashCast.is_colliding():
			is_moving = true
			started_move.emit()
			%SelectionSprite.visible = false
			car_history.hide_dots()
			crash()
			return
	move_to(grid_pos + svector)
#	move_to(Vector2i(20,10))
	car_history.show_target_at(grid_pos + svector)
	car_history.hide_dots()

func play_move_audio(turn: int):
	if GameState.is_sped_up: return
	play_replay_move_audio(svector.length(), turn)

func play_replay_move_audio(vec_len: float, turn_idx: int) -> void:
	$AudioVroom.pitch_scale = 0.8 + vec_len * 0.05
	$AudioVroom.play()
	if turn_idx % 2: $AudioVroom2.play()
	else: $AudioVroom3.play()
	TvLink.add_move_sound(self, vec_len, turn_idx)

func play_replay_crash_audio() -> void:
	$AudioBoom.play()
	TvLink.add_crash_sound(self)

## Sounds get quieter and stop far from the middle of the screen, this keeps them loud on a whole track
func set_audio_heard_everywhere() -> void:
	for player: AudioStreamPlayer2D in [$AudioVroom, $AudioVroom2, $AudioVroom3, $AudioBoom]:
		player.max_distance = 100000.0

func set_replay_physics_enabled(enabled: bool) -> void:
	var area: Area2D = get_node_or_null("Area2D")
	if area:
		area.set_deferred("monitoring", enabled)
		area.set_deferred("monitorable", enabled)

func move_to(new_pos: Vector2i):
	is_moving = true
	started_move.emit()
	%SelectionSprite.visible = false
	var tween_speed := anim_speed
	#predict_finish(next_move)
	#if GameState.is_sped_up:
		#tween_speed = anim_speed * 0.5
		# TODO predict crash
		#position = grid2pix(new_pos)
		#on_move_end()
	#else:
	tween_move = create_tween()
	tween_move.tween_property(self, "position", grid2pix(new_pos), anim_speed)
	tween_move.tween_callback(on_move_end)

## Only shows a move that the server is making or will make, end_server_move ends it
func play_server_move(input: Vector2i) -> void:
	if tween_move:
		tween_move.kill()
	update_pos_from_grid()
	is_moving = true
	started_move.emit()
	var target := grid_pos + svector + input
	selection_sprite.visible = false
	car_history.show_target_at(target)
	car_history.hide_dots()
	tween_move = create_tween()
	tween_move.tween_property(self, "position", grid2pix(target), anim_speed)

func play_server_crash() -> void:
	if tween_move:
		tween_move.kill()
	$AudioVroom.stop()
	play_replay_crash_audio()

func end_server_move() -> void:
	if tween_move:
		tween_move.kill()
	selection_sprite.visible = false
	car_history.hide_dots()
	update_pos_from_grid()
	end_turn()

func update_pos_from_grid():
	position = grid2pix(grid_pos)
#	car_history.update_vectors()

func on_move_end():
	await get_tree().create_timer(0.05).timeout
#	car_history.update_vectors()
	if is_crashed:
		return
	var prev_pos := grid2pix(grid_pos)
	grid_pos += svector
	var next_pos := grid2pix(grid_pos)
	# Swept geometric crossing check (tunneling-proof at any speed or Engine.time_scale)
	_check_swept_gates(prev_pos, next_pos)
	#calculate_distance_score()
	history.append(svector)
	apply_terrain_mod()
	end_turn()
	

func end_turn():
	update_draw()
	car_history.hide_target()
	turn_end.emit()
	is_moving = false
	is_crashed = false
	is_my_turn = false

func update_grid_from_pos():
	grid_pos = pix2grid(global_position)

## Returns whether this Car is placed first in the race
func is_first() -> bool:
	return race_pos == 1

## Returns whether this Car is placed last in the race
func is_last() -> bool:
	#return race_pos == GameState.cars.size()
	return false


## Returns true if using given input this turn would cross finish line.
## false otherwise
func predict_finish(input: Vector2i) -> bool:
	print('predicting finish')
	var next := svector + input
	$FinishLineCast.target_position = grid2pix(next)
	$FinishLineCast.force_shapecast_update()
	if $FinishLineCast.is_colliding():
		var col = $FinishLineCast.get_collider(0)
		print('col: %s' % [col.get_parent()])
	return $FinishLineCast.is_colliding()
	
## Returns true if using given input this turn would crash.
## false otherwise
func predict_crash(input: Vector2i) -> bool:
	var next := svector + input
	$CrashCast.target_position = grid2pix(next)
	$CrashCast.force_shapecast_update()
	if $CrashCast.is_colliding():
		var col = $CrashCast.get_collider(0)
		print('col: %s' % [col.get_parent()])
	return $CrashCast.is_colliding()


func crash():
	if is_crashed:
		return
	print('%s crashed' % [name])
	is_crashed = true
	last_turn_crashed = true
	crashed.emit()
	if tween_move:
		tween_move.stop()
	svector = Vector2i(0, 0)
	## TODO play crash anim here
	$AudioVroom.stop()
	play_replay_crash_audio()
	await get_tree().create_timer(0.3).timeout
	update_pos_from_grid()
	end_turn()

## Called when crossing the FinishLine centerline left -> right (+1 lap when valid).
func finish_enter():
	if svector.x > 0:
		var req_cps: int = track.get_checkpoint_count() if track else 0
		if laps < 0:
			# Crossing forward from behind start line (or after backing up): advances by +1
			laps += 1
			if laps == 0:
				next_checkpoint = 0
			finished.emit()
		elif req_cps == 0 or next_checkpoint >= req_cps:
			laps += 1
			next_checkpoint = 0
			finished.emit()
		else:
			print('%s crossed finish line without all checkpoints (%d/%d)!' % [name, next_checkpoint, req_cps])
			missed_checkpoint.emit()

## Called when crossing the FinishLine centerline right -> left (-1 lap, exact winding inverse).
func finish_exit():
	if svector.x < 0:
		var req_cps: int = track.get_checkpoint_count() if track else 0
		if req_cps == 0 or next_checkpoint == 0:
			laps -= 1

func checkpoint_enter(cp: Checkpoint):
	if laps < 0:
		return
	if cp.order_index == next_checkpoint and cp.is_valid_crossing(svector):
		next_checkpoint += 1
		print('%s cleared checkpoint %d/%d' % [name, next_checkpoint, track.get_checkpoint_count()])


## Exact segment-vs-AABB intersection returning entry t in [0, 1], or -1.0 if no hit.
func _segment_rect_t(a: Vector2, b: Vector2, rect: Rect2, require_start_outside: bool) -> float:
	if require_start_outside and rect.has_point(a):
		return -1.0
	var d := b - a
	var tmin := 0.0
	var tmax := 1.0
	if absf(d.x) < 1e-6:
		if a.x < rect.position.x or a.x > rect.end.x:
			return -1.0
	else:
		var tx1 := (rect.position.x - a.x) / d.x
		var tx2 := (rect.end.x - a.x) / d.x
		tmin = maxf(tmin, minf(tx1, tx2))
		tmax = minf(tmax, maxf(tx1, tx2))
		if tmin > tmax:
			return -1.0
	if absf(d.y) < 1e-6:
		if a.y < rect.position.y or a.y > rect.end.y:
			return -1.0
	else:
		var ty1 := (rect.position.y - a.y) / d.y
		var ty2 := (rect.end.y - a.y) / d.y
		tmin = maxf(tmin, minf(ty1, ty2))
		tmax = minf(tmax, maxf(ty1, ty2))
		if tmin > tmax:
			return -1.0
	if tmax < 0.0 or tmin > 1.0:
		return -1.0
	return maxf(0.0, tmin)


## Exact signed crossing of FinishLine's vertical sensor ray (hairline at fl_x - 0.5
## so integer grid dots ON fl_x sit consistently on the right side).
## Returns { "dir": +1 (left->right) | -1 (right->left) | 0, "t": parametric hit in [0,1] }.
func _check_finish_line_crossing(fl: FinishLine, from_pos: Vector2, to_pos: Vector2) -> Dictionary:
	var cut_x: float = fl.global_position.x - 0.5
	var y_range: Vector2 = fl.get_sensor_y_range()
	var left_before: bool = from_pos.x < cut_x
	var left_after: bool = to_pos.x < cut_x
	if left_before == left_after:
		return { "dir": 0, "t": -1.0 }
	var dx: float = to_pos.x - from_pos.x
	if absf(dx) < 1e-6:
		return { "dir": 0, "t": -1.0 }
	var t: float = (cut_x - from_pos.x) / dx
	var y_cross: float = lerpf(from_pos.y, to_pos.y, t)
	if y_cross < y_range.x or y_cross > y_range.y:
		return { "dir": 0, "t": -1.0 }
	return { "dir": 1 if left_before else -1, "t": t }


## Deterministic swept check along prev_pos -> next_pos for Checkpoints and FinishLine
## so high speeds, fast-forward simulation, or tall topological FinishLine hitboxes never
## tunnel, double-count, or misfire on vertical edge slides.
func _check_swept_gates(from_pos: Vector2, to_pos: Vector2) -> void:
	if not track or svector == Vector2i.ZERO:
		return
	var hits: Array[Dictionary] = []
	var pad := Vector2(12.0, 12.0)

	for cp in track.checkpoints:
		if not cp:
			continue
		var sz: Vector2 = cp.gate_size + pad * 2.0
		var rect := Rect2(cp.global_position - sz * 0.5, sz)
		var t := _segment_rect_t(from_pos, to_pos, rect, false)
		if t >= 0.0:
			hits.append({ "t": t, "kind": "cp", "node": cp })

	var fl: FinishLine = track.get_node_or_null("FinishLine") as FinishLine
	if fl:
		var cross := _check_finish_line_crossing(fl, from_pos, to_pos)
		var dir: int = int(cross["dir"])
		if dir != 0:
			hits.append({ "t": float(cross["t"]), "kind": "finish", "dir": dir })

	if hits.size() > 1:
		hits.sort_custom(func(h1: Dictionary, h2: Dictionary): return float(h1["t"]) < float(h2["t"]))

	for h in hits:
		if h["kind"] == "cp":
			checkpoint_enter(h["node"] as Checkpoint)
		elif h["kind"] == "finish":
			if int(h["dir"]) > 0:
				finish_enter()
			else:
				finish_exit()

#TODO should be a global or something idk
func grid2pix(g: Vector2) -> Vector2:
	return g * cell_size

func pix2grid(p: Vector2) -> Vector2i:
	return Vector2(round(p.x / cell_size), round(p.y / cell_size))


# collision with terrain TileMap
func _on_area_2d_body_entered(body):
	if is_server_driven:
		crash_predicted.emit()
		return
	print('entered body %s' % [body])
#	return
	crash()

# collision with area2d: another car, checkpoint, or out-of-bounds
# (FinishLine lap crossing is handled deterministically in _check_swept_gates via exact signed centerline crossing)
func _on_area_2d_area_entered(area):
	if area.get_parent() is FinishLine: return
	if is_server_driven:
		if area.has_meta("collision") or area.get_parent() is Car:
			crash_predicted.emit()
		return
	elif area.get_parent() is Checkpoint: checkpoint_enter(area.get_parent())
	elif area.has_meta("collision"): crash()
	elif is_my_turn and is_moving and area.get_parent() is Car: crash()

func _on_area_2d_area_exited(_area):
	pass
