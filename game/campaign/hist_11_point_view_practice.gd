extends Control
## A prepared illustration of the original display. It reads no live scene or survey records.
const BRIEF := "res://campaign/hist_11_reference_briefing.tscn"
const RADIUS_M := 100.0
const SPACING_M := 2.5
const REFRESH_DISTANCE_M := 30.0
const LIMIT := 18000
const BLOCKS := [
	[Vector3(-31, 0, -19), Vector3(-13, 12, 0)],
	[Vector3(-25, 0, 8), Vector3(-10, 19, 26)],
	[Vector3(0, 0, -27), Vector3(18, 16, -10)],
	[Vector3(6, 0, 9), Vector3(28, 10, 23)],
]
const SAMPLE_OVERLAY := [
	Vector3(-9, 0.6, -23), Vector3(-7, 0.6, -16), Vector3(-7, 0.6, -9), Vector3(-7, 0.6, -3),
	Vector3(-5, 0.6, 4), Vector3(-6, 0.6, 11), Vector3(-5, 0.6, 18), Vector3(-5, 0.6, 25),
]
var _point_mode := false
var _show_overlay := true
var _ground: PackedVector2Array
var _roofs: PackedVector2Array
var _walls: PackedVector2Array
var _point_ink: Node2D
@onready var _diagram: Control = $Center/Content/Diagram
@onready var _status: Label = $Center/Content/Status
@onready var _toggle: CheckButton = $Center/Content/Controls/Overlay


static func visibility(requested: bool, completed: bool, filter_unlocked: bool, survey_overlay: bool) -> Array[bool]:
	var enabled := requested and (completed or filter_unlocked)
	return [not enabled, enabled, not enabled and survey_overlay]


static func needs_refresh(enabled: bool, anchor: Variant, position: Vector3) -> bool:
	if not enabled or not position.is_finite():
		return false
	if anchor == null:
		return true
	return anchor is Vector3 and anchor.is_finite() and anchor.distance_squared_to(position) >= REFRESH_DISTANCE_M ** 2


func _ready() -> void:
	_make_scene_samples()
	_diagram.draw.connect(_draw_diagram)
	$Center/Content/Controls/Ordinary.pressed.connect(_select.bind(false))
	$Center/Content/Controls/Points.pressed.connect(_select.bind(true))
	_toggle.toggled.connect(_set_overlay)
	$Center/Content/Back.pressed.connect(_leave)
	$Center/Content/Controls/Ordinary.grab_focus()
	_select(false)


func _select(points: bool) -> void:
	_point_mode = points
	# The sample is illustrative. Do not modify or read any real unlock flag.
	if points:
		_status.text = "Scene point view: cyan terrain, walls and roofs. The sample survey overlay is hidden, not deleted."
	else:
		_status.text = "Ordinary city view. The amber dots are a separate, fictional survey overlay." if _show_overlay else 			"Ordinary city view. The sample survey overlay is turned off."
	# Build on first use; hiding a CanvasItem would mark its draw list
	# for reconstruction when shown again. Keep its own commands cached.
	if _point_mode and _point_ink == null:
		_point_ink = Node2D.new()
		_diagram.add_child(_point_ink)
		_point_ink.draw.connect(_draw_point_ink)
	if _point_ink != null:
		_point_ink.modulate.a = 1.0 if _point_mode else 0.0
	_diagram.queue_redraw()


func _set_overlay(value: bool) -> void:
	_show_overlay = value
	_select(_point_mode)


func _make_scene_samples() -> void:
	for x in range(-14, 15):
		for z in range(-12, 13):
			_ground.append(_project(Vector3(x * SPACING_M, 0, z * SPACING_M)))
	for box: Array in BLOCKS:
		var a: Vector3 = box[0]
		var b: Vector3 = box[1]
		for x in range(ceili((b.x - a.x) / SPACING_M)):
			for z in range(ceili((b.z - a.z) / SPACING_M)):
				_roofs.append(_project(Vector3(a.x + x * SPACING_M, b.y, a.z + z * SPACING_M)))
		for y in range(ceili(b.y / SPACING_M)):
			for x in range(ceili((b.x - a.x) / SPACING_M)):
				_walls.append(_project(Vector3(a.x + x * SPACING_M, y * SPACING_M, b.z)))
			for z in range(ceili((b.z - a.z) / SPACING_M)):
				_walls.append(_project(Vector3(b.x, y * SPACING_M, a.z + z * SPACING_M)))


func _project(point: Vector3) -> Vector2:
	return Vector2(360, 123) + Vector2(4.5 * (point.x - point.z), 1.53 * (point.x + point.z) - 3.6 * point.y)


func _fill(points: Array[Vector3], shade: Color) -> void:
	var path := PackedVector2Array()
	for point: Vector3 in points:
		path.append(_project(point))
	_diagram.draw_colored_polygon(path, shade)


func _draw_diagram() -> void:
	_diagram.draw_rect(Rect2(Vector2.ZERO, _diagram.size), Color("#101a22"))
	var shown := visibility(_point_mode, true, false, _show_overlay)
	if shown[0]:
		_fill([Vector3(-35, 0, -30), Vector3(35, 0, -30), Vector3(35, 0, 30), Vector3(-35, 0, 30)], Color("#273c43"))
		_fill([Vector3(-8, 0, -30), Vector3(-2, 0, -30), Vector3(-2, 0, 30), Vector3(-8, 0, 30)], Color("#314d54"))
		for index in [0, 2, 1, 3]:
			var box: Array = BLOCKS[index]
			var a: Vector3 = box[0]
			var b: Vector3 = box[1]
			var nw := Vector3(a.x, b.y, a.z)
			var ne := Vector3(b.x, b.y, a.z)
			var sw := Vector3(a.x, b.y, b.z)
			var se := Vector3(b.x, b.y, b.z)
			_fill([sw, se, Vector3(b.x, 0, b.z), Vector3(a.x, 0, b.z)], Color("#41646c"))
			_fill([ne, se, Vector3(b.x, 0, b.z), Vector3(b.x, 0, a.z)], Color("#36535e"))
			_fill([nw, ne, se, sw], Color("#68919a"))
	if shown[2]:
		for sample: Vector3 in SAMPLE_OVERLAY:
			_diagram.draw_circle(_project(sample), 3.2, Color("#efb474"), true, -1.0, true)


func _draw_point_ink() -> void:
	for samples in [[_ground, Color("#51a6b8")], [_walls, Color("#73cdd1")], [_roofs, Color("#b2edf1")]]:
		for at: Vector2 in samples[0]:
			_point_ink.draw_circle(at, 1.45, samples[1], true, -1.0, true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BRIEF)
