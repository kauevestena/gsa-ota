extends Control
## Synthetic fixed frame using the pinned Old Center runtime geometry. No campaign state.
const Camera = preload("res://science/camera_kernel.gd")
const Fit = preload("res://science/sidewalk_local_control.gd")
const DATA := "res://campaign/sidewalk_runtime_segments.json"
const BOARD := "res://campaign/university_offer_board.tscn"
const K := {"width":640,"height":480,"fx":440.0,"fy":440.0,"cx":320.0,"cy":240.0,"k1":-0.026}
const AXES := [[1.0,0.0,0.0],[0.0,0.0,-1.0],[0.0,1.0,0.0]]
const IDS := ["control_a", "control_b", "control_c"]
const LETTERS := ["A", "B", "C"]

var _controls: Dictionary
var _observations: Array
var _truth: Array
var _bias: Array
var _holdout: Array
var _observed_check: Array
var _corrected_check: Array
var _before_px := NAN
var _after_px := NAN

@onready var _frame: Control = $Center/Content/Frame
@onready var _selection: HBoxContainer = $Center/Content/Selection
@onready var _adjust: Button = $Center/Content/Actions/Adjust
@onready var _result: Label = $Center/Content/Result


func _ready() -> void:
	$Center/Content/Actions/Back.pressed.connect(_leave)
	_frame.draw.connect(_draw_frame)
	_adjust.pressed.connect(_apply_adjustment)
	for button: CheckButton in _selection.get_children():
		button.toggled.connect(_on_selection_changed)
	_selection.get_child(0).grab_focus()
	if not _prepare_segment():
		for button: CheckButton in _selection.get_children():
			button.disabled = true
		_adjust.disabled = true
		_result.text = "The pinned practice frame could not be loaded."
		return
	_frame.queue_redraw()


func _prepare_segment() -> bool:
	var file := FileAccess.open(DATA, FileAccess.READ)
	if file == null:
		return false
	var source: Variant = JSON.parse_string(file.get_as_text())
	if not source is Dictionary or not source.get("segments") is Array:
		return false
	for row: Dictionary in source.segments:
		if row.id != "sidewalk_seg_05":
			continue
		var east: float = row.center_enu_m[0]
		_truth = [east - 1.5, row.center_enu_m[1] - 7.5, 101.4]
		_bias = [_truth[0] + 0.35, _truth[1] - 0.43, _truth[2] + 0.28]
		_controls = row.published_controls_enu_m
		for id: String in IDS:
			var pixel := _project(_controls[id], _truth)
			if pixel.is_empty():
				return false
			_observations.append({"id": id, "pixel": pixel})
		_holdout = row.held_out_reference_enu_m.curb
		_observed_check = _project(_holdout, _truth)
		return not _observed_check.is_empty()
	return false


func _project(point: Array, origin: Variant) -> Array:
	var delta := [point[0] - origin[0], origin[2] - point[2], point[1] - origin[1]]
	var projection: Dictionary = Camera.project(K, delta)
	return projection.get("pixel", [])


func _on_selection_changed(_checked: bool) -> void:
	_corrected_check = []
	_before_px = NAN
	_after_px = NAN
	_result.text = "Select three distinct published marks, then adjust. The curb check stays out of the fit."
	_frame.queue_redraw()


func _apply_adjustment() -> void:
	var chosen: Array = []
	for i in _observations.size():
		if _selection.get_child(i).button_pressed:
			chosen.append(_observations[i])
	var result := Fit.fit(_bias, AXES, K, chosen, _controls)
	if not result.has("origin"):
		_result.text = "Need all three published marks (A, B and C)." if result.reason == "need_controls" else "This selection could not be used."
		return
	var biased_check := _project(_holdout, _bias)
	_corrected_check = _project(_holdout, result.origin)
	if biased_check.is_empty() or _corrected_check.is_empty():
		_result.text = "Could not compare the curb check in this view."
		return
	_before_px = _pixel_distance(biased_check, _observed_check)
	_after_px = _pixel_distance(_corrected_check, _observed_check)
	_result.text = "Independent curb check: %.2f px before → %.2f px after. Camera position moved %.2f m; its aim stayed fixed." % [_before_px, _after_px, result.correction_m]
	_frame.queue_redraw()


func _pixel_distance(a: Array, b: Array) -> float:
	return sqrt(pow(a[0] - b[0], 2) + pow(a[1] - b[1], 2))


func _plot(pixel: Array) -> Vector2:
	# Crop out unused border from the synthetic 640×480 frame; keep square display pixels.
	return Vector2(pixel[0] - 290.0, pixel[1] - 215.0) * 1.45 + Vector2(68, 42)


func _draw_frame() -> void:
	var font := get_theme_default_font()
	var bounds := Rect2(Vector2.ZERO, _frame.size)
	_frame.draw_rect(bounds, Color("#152632"))
	_frame.draw_rect(bounds.grow(-1), Color("#3e5968"), false)
	_frame.draw_string(font, Vector2(14, 24), "Synthetic image crop · Old Center, sidewalk 05", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#b9cdd6"))
	for i in _observations.size():
		var pt := _plot(_observations[i].pixel)
		var color := Color("#91f0b1") if _selection.get_child(i).button_pressed else Color("#a9bdc8")
		_frame.draw_circle(pt, 6, color)
		_frame.draw_string(font, pt + Vector2(11, -7), LETTERS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, color)
	if not _corrected_check.is_empty():
		var check := _plot(_observed_check)
		var prior := _plot(_project(_holdout, _bias))
		_frame.draw_line(prior, check, Color("#f5bd7a"), 2.0, true)
		_frame.draw_circle(prior, 5, Color("#f5bd7a"), false, 1.5)
		_frame.draw_circle(check, 7, Color("#fff0ad"), false, 2.0)
		_frame.draw_string(font, check + Vector2(15, 18), "Curb check", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#fff0ad"))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BOARD)
