class_name MenuBackground
extends Control

## Stylized vector-grid background with valid vector-race trails whose every start
## and end dot sits strictly on an integer grid crossing (gx * CELL, gy * CELL).
const CELL := 48.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.055, 0.075, 0.115, 1.0))

	# Minor and major grid lines at exact integer multiples of CELL
	var minor := Color(0.16, 0.22, 0.36, 0.25)
	var major := Color(0.20, 0.30, 0.52, 0.45)

	var cols := int(ceil(s.x / CELL)) + 1
	for x in range(cols):
		var px := x * CELL
		var is_major := (x % 5 == 0)
		draw_line(Vector2(px, 0), Vector2(px, s.y), major if is_major else minor, 2.0 if is_major else 1.0)

	var rows := int(ceil(s.y / CELL)) + 1
	for y in range(rows):
		var py := y * CELL
		var is_major := (y % 5 == 0)
		draw_line(Vector2(0, py), Vector2(s.x, py), major if is_major else minor, 2.0 if is_major else 1.0)

	# Anchor trails in integer grid coordinates (all start & end dots sit on exact grid crossings).
	# Each step obeys Vector Race acceleration rules (|dv.x| <= 1, |dv.y| <= 1).
	var base_y := maxi(16, int(floor(s.y / CELL)) - 2)
	var trails := [
		{
			"color": Color(0.58, 0.24, 0.98, 0.48), # Purple (Player)
			"start": Vector2i(1, base_y - 3),
			"steps": [
				Vector2i(2, -1), Vector2i(3, -2), Vector2i(4, -3),
				Vector2i(5, -3), Vector2i(6, -2), Vector2i(6, -1),
				Vector2i(6, -1), Vector2i(5, -2), Vector2i(5, -2),
				Vector2i(5, -1),
			],
		},
		{
			"color": Color(0.95, 0.24, 0.24, 0.46), # Red (Car)
			"start": Vector2i(2, base_y - 1),
			"steps": [
				Vector2i(2, -1), Vector2i(3, -2), Vector2i(4, -2),
				Vector2i(5, -2), Vector2i(6, -1), Vector2i(6, 0),
				Vector2i(6, -1), Vector2i(5, -2), Vector2i(5, -2),
				Vector2i(4, -2),
			],
		},
		{
			"color": Color(0.08, 0.72, 0.50, 0.46), # Teal (Car2)
			"start": Vector2i(3, base_y),
			"steps": [
				Vector2i(2, 0), Vector2i(3, -1), Vector2i(4, -1),
				Vector2i(5, -2), Vector2i(6, -2), Vector2i(6, -1),
				Vector2i(6, -1), Vector2i(5, -2), Vector2i(5, -3),
				Vector2i(4, -3),
			],
		},
	]

	var outline_col := Color(0.03, 0.04, 0.08, 0.85)
	var dot_radius := 7.0

	for tr in trails:
		var base_col: Color = tr["color"]
		var cur: Vector2i = tr["start"]
		var steps: Array = tr["steps"]
		var pts: Array[Vector2] = [Vector2(cur) * CELL]
		for st in steps:
			cur += st as Vector2i
			pts.append(Vector2(cur) * CELL)

		var seg_count := pts.size() - 1
		for i in range(seg_count):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var v := b - a
			var seg_len := v.length()
			if seg_len < 1.0:
				continue
			var dir := v / seg_len

			# Progressive subtle fade from oldest segment to brightest leading arrow
			var t := float(i + 1) / float(seg_count)
			var col := Color(base_col.r, base_col.g, base_col.b, base_col.a * (0.55 + 0.45 * t))
			var shaft_w := 5.5 + 2.0 * t
			var head_len := minf(32.0 + 6.0 * t, seg_len * 0.55)
			var head_angle := 0.46

			# Arrowhead tip touches the edge of the destination grid-crossing dot so the whole head is crisp & unobstructed
			var tip := b - dir * (dot_radius + 1.0)
			var shaft_end := tip - dir * (head_len * 0.72)
			var shaft_start := a + dir * (dot_radius - 1.0)

			# Outlined shaft
			if (shaft_end - shaft_start).dot(dir) > 0.0:
				draw_line(shaft_start, shaft_end, outline_col, shaft_w + 4.0, true)
				draw_line(shaft_start, shaft_end, col, shaft_w, true)

			# Big bold outlined arrowhead (matching in-game Vector arrow style)
			var e1 := tip - dir.rotated(head_angle) * head_len
			var e2 := tip - dir.rotated(-head_angle) * head_len
			var poly := PackedVector2Array([tip, e1, e2])
			var poly_closed := PackedVector2Array([tip, e1, e2, tip])
			draw_colored_polygon(poly, col)
			draw_polyline(poly_closed, outline_col, 2.2, true)

		# Draw crisp dots centered strictly on every grid crossing
		for idx in range(pts.size()):
			var p: Vector2 = pts[idx]
			var t_dot := float(idx) / float(maxi(1, seg_count))
			var dot_col := Color(base_col.r, base_col.g, base_col.b, minf(1.0, base_col.a * (0.75 + 0.55 * t_dot))).lightened(0.22)
			draw_circle(p, dot_radius + 2.0, outline_col)
			draw_circle(p, dot_radius - 1.0, dot_col)
