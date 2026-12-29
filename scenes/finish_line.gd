@tool
class_name FinishLine
extends Node2D

## How many grid cells (64 px) the invisible lap-sensor extends UP from the FinishLine center.
@export var sensor_up_cells: float = 6.0:
	set(value):
		sensor_up_cells = maxf(4.0, value)
		_apply_sensor_shape()

## How many grid cells (64 px) the invisible lap-sensor extends DOWN from the FinishLine center.
@export var sensor_down_cells: float = 6.0:
	set(value):
		sensor_down_cells = maxf(4.0, value)
		_apply_sensor_shape()

const CELL_SIZE := 64.0
const SENSOR_HALF_WIDTH_WORLD := 64.0


func _ready() -> void:
	_apply_sensor_shape()


func _apply_sensor_shape() -> void:
	var shape_node: CollisionShape2D = get_node_or_null("Area2D/CollisionShape2D")
	if not shape_node:
		return
	var sx: float = maxf(0.001, absf(scale.x))
	var sy: float = maxf(0.001, absf(scale.y))
	var up_px: float = sensor_up_cells * CELL_SIZE
	var down_px: float = sensor_down_cells * CELL_SIZE
	var total_h_world: float = up_px + down_px
	var center_y_world: float = (down_px - up_px) * 0.5
	var rect := RectangleShape2D.new()
	rect.size = Vector2((SENSOR_HALF_WIDTH_WORLD * 2.0) / sx, total_h_world / sy)
	shape_node.shape = rect
	shape_node.position = Vector2(0.0, center_y_world / sy)


## Returns world-space [y_min, y_max] covered by this FinishLine's vertical sensor ray.
func get_sensor_y_range() -> Vector2:
	var cy := global_position.y
	return Vector2(cy - sensor_up_cells * CELL_SIZE, cy + sensor_down_cells * CELL_SIZE)
