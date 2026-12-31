extends Control
## The original fictional ENU reference. This never places anything in OTA.

const WEST := 501350.0
const EAST := 501650.0
const NORTH := 7400836.0
const ROAD_UP := 99.65
const APPROACH := 8.0
const HALF_WIDTH := 2.0
const ROAD_WIDTH := 13.5
const OFFICE_UP_TOLERANCE := 0.40
const MIN_UP := 98.0
const MAX_UP := 103.0
const PADS := [[501342, 7400836, 100], [501450, 7400836, 100],
	[501550, 7400836, 100], [501658, 7400836, 100]]
const CHECK_PANEL_HALF_WIDTH_M := 0.8
const CHECKS := [[501400, 7400836, 99.69], [501500, 7400836, 99.73],
	[501600, 7400836, 99.77]]
const RISE := [0.04, 0.08, 0.12]

const TEXT := Color("#e0ece7")
const ROAD := Color("#506360")
const LANE := Color("#cbb790")
const OFFICE := Color("#83caae")
const PAD := Color("#86bdde")
const CHECK := Color("#f0cf83")


static func contains(enu: Array) -> bool:
	return WEST - APPROACH <= enu[0] and enu[0] <= EAST + APPROACH \
		and absf(enu[1] - NORTH) <= HALF_WIDTH and MIN_UP < enu[2] and enu[2] < MAX_UP


# Original review support after the recipe choice; not a port delivery gate.
static func office_contains(enu: Array) -> bool:
	return WEST <= enu[0] and enu[0] <= EAST and absf(enu[1] - NORTH) <= HALF_WIDTH \
		and absf(enu[2] - ROAD_UP) <= OFFICE_UP_TOLERANCE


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
		draw_line(Vector2(_x(edge), 64), Vector2(_x(edge), 112), TEXT, 1.0)
	for i in PADS.size():
		var x := _x(PADS[i][0])
		draw_rect(Rect2(Vector2(x - 4, 86), Vector2(8, 8)), PAD)
		_text(Vector2(x - 8, 124), "P" + str(i + 1), 14, PAD)
	for i in CHECKS.size():
		var x := _x(CHECKS[i][0])
		draw_circle(Vector2(x, 90), 4, CHECK)
		_text(Vector2(x - 35, 73), "C%d +%.0f cm" % [i + 1, RISE[i] * 100.0], 14, CHECK)
	_text(Vector2(170, 145), "Driving lane: 316 m including both 8 m approaches", 15, LANE)
	draw_rect(Rect2(Vector2(_x(WEST), 158), Vector2(_x(EAST) - _x(WEST), 7)), OFFICE)
	_text(Vector2(170, 185), "Office pavement crop: 300 m between the approaches", 15, OFFICE)
	_text(Vector2(32, 214), "■  Field upload pad (P1–P4)", 15, PAD)
	_text(Vector2(364, 214), "●  Raised check panel top (C1–C3)", 15, CHECK)
	draw_line(Vector2(18, 229), Vector2(712, 229), ROAD, 1.0)
	_text(Vector2(25, 255), "Cross-section", 19)
	_text(Vector2(25, 280), "13.5 m road vs. 4 m survey lane", 15)
	draw_rect(Rect2(Vector2(290, 245), Vector2(135, 15)), ROAD)
	draw_rect(Rect2(Vector2(337.5, 245), Vector2(40, 15)), LANE)
	_text(Vector2(445, 255), "Lane height: 98 < U < 103 m", 16)
	_text(Vector2(445, 280), "Office height: 99.65 m ± 0.40 m", 15, OFFICE)
