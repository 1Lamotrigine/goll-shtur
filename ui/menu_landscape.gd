extends Control

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#a4e1dc"))
	var scale_factor := minf(size.x / 1000.0, size.y / 600.0)
	draw_circle(size * Vector2(0.82, 0.21), 53 * scale_factor, Color("#ffe39a"), true, -1, true)
	for center: Vector2 in [size * Vector2(0.15, 0.22), size * Vector2(0.87, 0.34)]:
		for offset: Vector2 in [Vector2(-24, 5), Vector2.ZERO, Vector2(23, 6)]:
			draw_circle(center + offset * scale_factor, (24 if offset == Vector2.ZERO else 18) * scale_factor, Color("#f6faf0"), true, -1, true)
	for layer in 2:
		var hill := PackedVector2Array([Vector2(0, size.y)])
		for i in 81:
			var x := i / 80.0
			var y := 0.67 + 0.16 * layer + 0.09 * sin(x * 7.0 + layer * 2.3)
			hill.append(Vector2(x * size.x, y * size.y))
		hill.append(size)
		draw_colored_polygon(hill, Color("#80bba0") if layer == 0 else Color("#549581"))
