extends Control
## A compact diagram of the job's viewpoints in the survey's local ENU frame.

const MAP_SIZE := Vector2(144, 112)
const PIXELS_PER_METRE := 1.82
const ROAD_LOOP := [
	Vector3(-20, 0, -27), Vector3(20, 0, -27), Vector3(20, 0, 27),
	Vector3(-20, 0, 27), Vector3(-20, 0, -27),
]

var near_marks: Array[Vector3] = []
var overview: Vector3
var car: Node3D
var _last_pose := Transform3D.IDENTITY
var _had_draw := false
var _arrow: Node2D


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -MAP_SIZE.x - 16.0
	offset_right = -16.0
	offset_top = 12.0
	offset_bottom = MAP_SIZE.y + 12.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Keep the authored road, marks and label cached while only the car moves.
	_arrow = Node2D.new()
	add_child(_arrow)
	_arrow.draw.connect(_draw_arrow)
	_arrow.hide()


func _process(_delta: float) -> void:
	if not visible:
		_had_draw = false
		return
	if not is_instance_valid(car):
		if _arrow.visible:
			_arrow.hide()
		_had_draw = false
		return
	var pose := car.global_transform
	if not _had_draw or not pose.is_equal_approx(_last_pose):
		_last_pose = pose
		_had_draw = true
		var forward := -pose.basis.z
		var heading := Vector2(forward.z, -forward.x).normalized()
		if heading == Vector2.ZERO:
			_arrow.hide()
			return
		var center := _project(pose.origin).clamp(Vector2(7, 7), MAP_SIZE - Vector2(7, 7))
		_arrow.transform = Transform2D(heading, heading.orthogonal(), center)
		if not _arrow.visible:
			_arrow.show()


func _draw() -> void:
	# Use the canvas polygon path shared by the map's other shapes, rather
	# than a separate translucent rectangle pipeline on the first survey.
	draw_colored_polygon(PackedVector2Array([
		Vector2.ZERO, Vector2(MAP_SIZE.x, 0), MAP_SIZE, Vector2(0, MAP_SIZE.y),
	]), Color("#161c1be8"))
	draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), Color("#766b50"), false, 1.0)
	var road := PackedVector2Array()
	for corner in ROAD_LOOP:
		road.append(_project(corner))
	draw_polyline(road, Color("#4f544c"), 10.0, true)
	for mark in near_marks:
		draw_circle(_project(mark), 2.6, Color("#d4a85f"), true, -1.0, true)
	draw_circle(_project(overview), 3.6, Color("#83becd"), true, -1.0, true)
	draw_string(ThemeDB.fallback_font, Vector2(7, 15), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#ddd4bd"))


func _draw_arrow() -> void:
	# Only its 2D transform changes; keep the polygon command on the canvas.
	_arrow.draw_colored_polygon(PackedVector2Array([
		Vector2(6.5, 0.0), Vector2(-4.5, 4.0),
		Vector2(-2.0, 0.0), Vector2(-4.5, -4.0),
	]), Color("#eee8d8"))


func _project(point: Vector3) -> Vector2:
	# The street survey defines east as world +Z and north as world +X.
	return MAP_SIZE * 0.5 + Vector2(point.z, -point.x) * PIXELS_PER_METRE
