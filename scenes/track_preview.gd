class_name TrackPreview
extends Control

## Draws a crisp blueprint-style mini silhouette of a track from its corner tile coordinates.
var track_points: Array = []
var finish_tile: Vector2 = Vector2.ZERO
var accent_color: Color = Color(0.3, 0.85, 0.55, 1.0)


func setup(points: Array, finish: Vector2, color: Color) -> void:
	track_points = points
	finish_tile = finish
	accent_color = color
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.06, 0.10, 0.14, 0.95))

	# Subtle blueprint grid
	var grid_col := Color(0.18, 0.30, 0.42, 0.22)
	var step := 20.0
	var x := step
	while x < size.x:
		draw_line(Vector2(x, 0), Vector2(x, size.y), grid_col, 1.0)
		x += step
	var y := step
	while y < size.y:
		draw_line(Vector2(0, y), Vector2(size.x, y), grid_col, 1.0)
		y += step

	draw_rect(rect, Color(0.25, 0.38, 0.52, 0.45), false, 2.0)

	if track_points.size() < 3:
		return

	# Compute bounding box of the tile loop and center it with padding
	var min_p := Vector2(999, 999)
	var max_p := Vector2(-999, -999)
	for p in track_points:
		var v: Vector2 = p
		min_p.x = minf(min_p.x, v.x)
		min_p.y = minf(min_p.y, v.y)
		max_p.x = maxf(max_p.x, v.x)
		max_p.y = maxf(max_p.y, v.y)

	var span := max_p - min_p
	span.x = maxf(span.x, 1.0)
	span.y = maxf(span.y, 1.0)

	var pad := 22.0
	var avail := size - Vector2(pad * 2.0, pad * 2.0)
	var scale_f := minf(avail.x / span.x, avail.y / span.y)
	var drawn_size := span * scale_f
	var origin := (size - drawn_size) * 0.5

	var poly := PackedVector2Array()
	for p in track_points:
		var v: Vector2 = p
		poly.append(origin + (v - min_p) * scale_f)
	poly.append(poly[0])

	# Grass halo, asphalt track ribbon, and glowing vector center-line
	draw_polyline(poly, Color(0.10, 0.42, 0.22, 0.55), 14.0, true)
	draw_polyline(poly, Color(0.32, 0.32, 0.35, 1.0), 9.0, true)
	draw_polyline(poly, accent_color, 3.0, true)

	# Finish line tick mark (vertical red/white bar across the horizontal start tile)
	var fl := origin + (finish_tile - min_p) * scale_f
	draw_line(fl + Vector2(0, -8), fl + Vector2(0, 8), Color(0.95, 0.22, 0.22, 1.0), 4.0, true)
	draw_circle(fl, 3.0, Color(1.0, 0.95, 0.4, 1.0))
