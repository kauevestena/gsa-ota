extends Node3D

const Job = preload("res://training/facade_job.gd")
const SurveyCar = preload("res://street/survey_car.gd")
const SurveyMap = preload("res://street/survey_route_map.gd")
const STREET_ORIGIN := Vector3(-25.84, 0.33, 1.0)
const SLOT := "user://depot-quarter-survey.json"

var _job: Job
var _hud: Label
var _route_map := SurveyMap.new()

@onready var _car: SurveyCar = $"../SurveyCar"


func _ready() -> void:
	_hud = Label.new()
	_hud.name = "StreetSurveyStatus"
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_theme_font_size_override("font_size", 15)
	_hud.add_theme_color_override("font_color", Color("#eee8d8"))
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("#161c1be8")
	plate.border_color = Color("#b19457")
	plate.border_width_top = 2
	plate.content_margin_left = 10.0
	plate.content_margin_right = 10.0
	plate.content_margin_top = 6.0
	plate.content_margin_bottom = 8.0
	_hud.add_theme_stylebox_override("normal", plate)
	$"../HUD".add_child(_hud)
	_hud.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hud.visible = false
	_route_map.car = _car
	_route_map.visible = false
	$"../HUD".add_child(_route_map)
	for feature in Job.Contract.FEATURES:
		var center: Array = Job.SCENE[feature]
		_marker(_street_position(Vector3(center[0], center[1], center[2])),
			Vector3(0.045, 2.0, 2.0), Color("#63776b"))
	for easting in [-3.0, -1.5, 0.0, 1.5, 3.0]:
		var near_mark := _street_position(Vector3(easting, 10.0, -0.318))
		_marker(near_mark, Vector3(0.35, 0.018, 0.35), Color("#b89053"))
		_route_map.near_marks.append(near_mark)
	var overview := _street_position(Vector3(0, 0, -0.288))
	_marker(overview, Vector3(0.49, 0.018, 0.49), Color("#668b99"))
	_route_map.overview = overview


func _process(_delta: float) -> void:
	_hud.visible = _car.occupied
	_route_map.visible = _car.occupied and _job != null
	if _job == null and _car.occupied:
		_show_status("F  Accept or resume facade survey")


func _unhandled_key_input(event: InputEvent) -> void:
	if not _car.occupied or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F:
			if _job == null:
				_job = Job.new()
				var result := _job.open(SLOT)
				var status := "Survey the three panels. Use the amber near marks and the blue overview mark."
				if result.blocked:
					status = "Save slot unavailable."
				elif result.resumed:
					status = "Survey restored."
				_refresh(status)
		KEY_C:
			if _job != null:
				var mount := _to_enu(_car.global_transform * SurveyCar.SURVEY_MOUNT - STREET_ORIGIN)
				var speed := _to_enu(_car.get_real_velocity())
				_refresh(_job.capture([mount.x, mount.y, mount.z], [speed.x, speed.y, speed.z]))
		KEY_Q:
			if _job != null:
				_refresh("Reprocessed saved observations.")
		KEY_ENTER:
			if _job != null:
				_refresh(_job.deliver())


func _refresh(status: String) -> void:
	var state := _job.inspect()
	var report: Dictionary = state.report
	var product: Dictionary = state.product
	var qc: String = {
		"missing_features": "Capture from distinct viewpoints.",
		"coverage_limit": "Coverage incomplete. Recollect from the blue overview mark.",
		"approved": "Ready to deliver.",
		"rmse_limit": "Independent check error is too large.",
		"quality_limit": "Too few qualified observations.",
	}.get(report.qc, "QC unavailable.")
	if state.settled:
		qc = "Delivered."
	var rmse := "—" if report.rmse_m == null else "%.3f m" % report.rmse_m
	var panel_summary := PackedStringArray()
	for index in Job.Contract.FEATURES.size():
		var known: Array = product.cell_ids[Job.Contract.FEATURES[index]]
		var cells := PackedStringArray()
		for cell in [3, 4, 1, 2]:
			cells.append("■" if cell in known else "□")
		panel_summary.append("ABC"[index] + " " + "".join(cells))
	_show_status("%s\n%s  ·  %d/12 m²  ·  RMSE %s  ·  %d Coords\n%s\nC  Capture    Q  QC    Enter  Deliver" % [
		qc, "  ".join(panel_summary), product.area_m2, rmse, state.ledger, status])


func _show_status(message: String) -> void:
	if message == _hud.text:
		return
	_hud.text = message
	var card_size := _hud.get_combined_minimum_size()
	_hud.offset_left = 16.0
	_hud.offset_right = 16.0 + card_size.x
	_hud.offset_top = -12.0 - card_size.y
	_hud.offset_bottom = -12.0


func _to_enu(street: Vector3) -> Vector3:
	return Vector3(street.z, street.x, street.y)


func _street_position(enu: Vector3) -> Vector3:
	return STREET_ORIGIN + Vector3(enu.y, enu.z, enu.x)


func _marker(center: Vector3, size: Vector3, color: Color) -> void:
	var marker := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	marker.mesh = mesh
	marker.material_override = paint
	marker.position = center
	add_child(marker)
