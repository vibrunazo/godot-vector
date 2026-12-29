class_name Checkpoint
extends Node2D

## Ordered directional checkpoint gate used on tracks with crossings (e.g. Figure-8)
## to enforce crossing in the right direction and prevent shortcuts.
@export var order_index: int = 0
@export var required_direction: Vector2 = Vector2.RIGHT
@export var curve_offset: float = 0.0
@export var gate_size: Vector2 = Vector2(64, 512)

@onready var area: Area2D = $Area2D
@onready var shape_node: CollisionShape2D = $Area2D/CollisionShape2D


func _ready() -> void:
	if shape_node and shape_node.shape is RectangleShape2D:
		var rect_shape: RectangleShape2D = shape_node.shape.duplicate()
		rect_shape.size = gate_size
		shape_node.shape = rect_shape
	queue_redraw()


func is_valid_crossing(velocity: Vector2i) -> bool:
	var v := Vector2(velocity)
	if v.length_squared() <= 0.0:
		return false
	return v.dot(required_direction.normalized()) > 0.0


func _draw() -> void:
	# Draw crisp translucent painted road chevrons showing the required direction
	var dir := required_direction.normalized()
	if dir.length_squared() < 0.01:
		return
	var perp := Vector2(-dir.y, dir.x)
	var col := Color(0.98, 0.89, 0.24, 0.78)
	var out_col := Color(0.05, 0.05, 0.04, 0.72)

	var offsets: Array[float] = [-140.0, 0.0, 140.0]
	for offset_p: float in offsets:
		var center: Vector2 = perp * offset_p
		var tip: Vector2 = center + dir * 68.0
		var wing1: Vector2 = center - dir * 44.0 + perp * 56.0
		var wing2: Vector2 = center - dir * 44.0 - perp * 56.0
		var inner: Vector2 = center - dir * 10.0
		var pts := PackedVector2Array([tip, wing1, inner, wing2])
		var closed := PackedVector2Array([tip, wing1, inner, wing2, tip])
		draw_colored_polygon(pts, col)
		draw_polyline(closed, out_col, 4.5, true)
