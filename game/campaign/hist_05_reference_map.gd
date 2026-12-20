extends Control
## Read-only diagram in original fictional coordinates; no port route or save.
const HALF_WIDTH := 2.25
const LEGS := [
	[[500900, 7401130, 100], [500900, 7400900, 100]],
	[[500900, 7400900, 100], [501130, 7400900, 100]],
]
const STOPS := [
	[500906, 7401030, 102], [500906, 7401070, 102], [500906, 7401110, 102],
	[501030, 7400906, 102], [501070, 7400906, 102], [501110, 7400906, 102],
]
const LANE := Color("#cbb790")
const SIGN := Color("#7dc6ef")
const TEXT := Color("#e0ece7")


static func contains(enu: Array) -> bool:
	for leg: Array in LEGS:
		var inside := true
		for axis in 2:
			inside = inside and enu[axis] >= minf(leg[0][axis], leg[1][axis]) - HALF_WIDTH \
				and enu[axis] <= maxf(leg[0][axis], leg[1][axis]) + HALF_WIDTH
		if inside:
			return true
	return false


func _point(enu: Array) -> Vector2:
	# Subtract the origin in doubles before creating a screen vector.
	return Vector2(90, 270) + Vector2(enu[0] - 500900, 7400900 - enu[1]) * 0.94


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#142526"))
	var font := get_theme_font("font", "Label")
	var width := HALF_WIDTH * 2.0 * 0.94
	for leg: Array in LEGS:
		draw_line(_point(leg[0]), _point(leg[1]), LANE, width)
	for i in STOPS.size():
		var p := _point(STOPS[i])
		draw_circle(p, 3.5, SIGN)
		var label := ("P" if i < 3 else "W") + str(i % 3 + 1)
		var shift := Vector2(10, -5) if i < 3 else Vector2(-10, -13)
		draw_string(font, p + shift, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TEXT)
	draw_string(font, Vector2(15, 28), "North ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
	draw_string(font, Vector2(22, 142), "Port", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, TEXT)
	draw_string(font, Vector2(146, 297), "Waterfront → east", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, TEXT)
	draw_line(Vector2(345, 36), Vector2(345, 285), Color("#465c58"), 1.0)
	draw_string(font, Vector2(385, 57), "Roadside cross-section", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, TEXT)
	draw_string(font, Vector2(385, 82), "Enlarged for clarity", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TEXT)
	var center := Vector2(491, 147)
	draw_rect(Rect2(center - Vector2(42.75, 9), Vector2(85.5, 18)), LANE)
	draw_line(center - Vector2(0, 23), center + Vector2(0, 24), TEXT, 2.0)
	draw_circle(center + Vector2(114, 0), 6, SIGN)
	draw_line(center + Vector2(2, 40), center + Vector2(112, 40), SIGN, 1.5)
	draw_string(font, Vector2(503, 211), "6 m from center", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
	draw_string(font, Vector2(385, 247), "Lane: 4.50 m wide", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
	draw_string(font, Vector2(385, 273), "Blue: roadside sign, outside the lane", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
