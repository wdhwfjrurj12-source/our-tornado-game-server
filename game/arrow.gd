extends Control
func _ready()-> void:
	custom_minimum_size = Vector2(46, 46)
	pivot_offset = Vector2(23, 23)
func _draw()-> void:
	var pts: = PackedVector2Array([
		Vector2(23, 2), Vector2(40, 34), Vector2(23, 25), Vector2(6, 34)
	])
	draw_colored_polygon(pts, Color(1, 0.25, 0.18))
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.2, 0, 0), 2.0)
