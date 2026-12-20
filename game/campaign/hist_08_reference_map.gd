extends Control
## The original fictional ENU reference. This never places anything in OTA.

const WEST := 501350.0
const EAST := 501650.0
const NORTH := 7400836.0
const ROAD_UP := 99.65
const APPROACH := 8.0
const HALF_WIDTH := 2.0
const ROAD_WIDTH := 13.5
const MIN_UP := 98.0
const MAX_UP := 103.0
const PADS := [[501342, 7400836, 100], [501450, 7400836, 100],
	[501550, 7400836, 100], [501658, 7400836, 100]]
const CHECKS := [[501400, 7400836, 99.69], [501500, 7400836, 99.73],
	[501600, 7400836, 99.77]]
const RISE := [0.04, 0.08, 0.12]

const TEXT := Color("#e0ece7")
const ROAD := Color("#506360")
const LANE := Color("#cbb790")
const PAD := Color("#86bdde")
const CHECK := Color("#f0cf83")


static func contains(enu: Array) -> bool:
	return WEST - APPROACH <= enu[0] and enu[0] <= EAST + APPROACH \
		and absf(enu[1] - NORTH) <= HALF_WIDTH and MIN_UP < enu[2] and enu[2] < MAX_UP


func _x(east: float) -> float:
	# Subtract fictional origin before converting into the screen coordinate.
	return 70.0 + (east - WEST) * 2.0


func _text(at: Vector2, label: String, points: int = 16, tint: Color = TEXT) -> void:
	draw_string(get_theme_font("font", "Label"), at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, points, tint)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#142526"))
	_text(Vector2(18, 26), "West to east · Northing 7,400,836 m", 20)
	_text(Vector2(510, 26), "North ↑  East →", 15)
	_text(Vector2(38, 55), "8 m west approach", 14)
	_text(Vector2(544, 55), "8 m east approach", 14)
	var x0 := _x(WEST - APPROACH)
	var x1 := _x(EAST + APPROACH)
	# Along-route scale is uniform. The full road surface is shown only in section.
	draw_rect(Rect2(Vector2(x0, 86), Vector2(x1 - x0, 8)), LANE)
	for edge: float in [WEST, EAST]:
		draw_line(Vector2(_x(edge), 64), Vector2(_x(edge), 111), TEXT, 1.0)
	for i in PADS.size():
		var x := _x(PADS[i][0])
		draw_rect(Rect2(Vector2(x - 4, 86), Vector2(8, 8)), PAD)
		_text(Vector2(x - 8, 124), "P" + str(i + 1), 14, PAD)
	for i in CHECKS.size():
		var x := _x(CHECKS[i][0])
		draw_circle(Vector2(x, 90), 4, CHECK)
		_text(Vector2(x - 35, 73), "C%d +%.0f cm" % [i + 1, RISE[i] * 100.0], 14, CHECK)
	_text(Vector2(208, 145), "300 m nominal avenue · 316 m including approaches", 15)
	_text(Vector2(32, 174), "■  Field upload pad (P1–P4)", 15, PAD)
	_text(Vector2(364, 174), "●  Raised check panel top (C1–C3)", 15, CHECK)
	draw_line(Vector2(18, 189), Vector2(712, 189), ROAD, 1.0)
	_text(Vector2(25, 217), "Cross-section", 19)
	_text(Vector2(25, 242), "13.5 m road vs. 4 m survey lane", 15)
	draw_rect(Rect2(Vector2(290, 207), Vector2(135, 15)), ROAD)
	draw_rect(Rect2(Vector2(337.5, 207), Vector2(40, 15)), LANE)
	_text(Vector2(445, 217), "Lane height: 98 < U < 103 m", 16)
	_text(Vector2(445, 242), "Road level: 99.65 m", 15)
