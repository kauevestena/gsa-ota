extends Node3D

const Job = preload("res://training/facade_job.gd")
const SurveyCar = preload("res://street/survey_car.gd")
const SurveyMap = preload("res://street/survey_route_map.gd")
const StatusCard = preload("res://street/survey_status_card.gd")
const STREET_ORIGIN := Vector3(-25.84, 0.33, 1.0)
const SLOT := "user://depot-quarter-survey.json"
const CONFIRM_SAMPLE_RATE := 22050
const COVERAGE_WARMUP_DELAY_TICKS := 12
# Cache only fixed samples; every entry still creates its own one-shot resource.
static var _confirmation_pcm := PackedByteArray()

var _job: Job
var _coverage_warmup_attempt := 0
var _hud := StatusCard.new()
var _shutter := AudioStreamPlayer.new()
var _route_map := SurveyMap.new()

@onready var _car: SurveyCar = $"../SurveyCar"


func _ready() -> void:
	_shutter.name = "SurveyShutter"
	_shutter.stream = _shutter_click()
	_shutter.volume_db = -10.0
	add_child(_shutter)
	$"../HUD".add_child(_hud)
	_hud.visible = false
	get_parent().boarding_started.connect(_prepare_coverage_font)
	_route_map.car = _car
	_route_map.visible = false
	var panels: Array[Vector3] = []
	for feature in Job.Contract.FEATURES:
		var center: Array = Job.SCENE[feature]
		panels.append(_street_position(Vector3(center[0], center[1], center[2])))
	_marker_batch("SurveyPanelMarkers", panels, Vector3(0.045, 2.0, 2.0), Color("#63776b"))
	for easting in [-3.0, -1.5, 0.0, 1.5, 3.0]:
		var near_mark := _street_position(Vector3(easting, 10.0, -0.318))
		_route_map.near_marks.append(near_mark)
	_marker_batch("SurveyNearMarkers", _route_map.near_marks, Vector3(0.35, 0.018, 0.35), Color("#b89053"))
	var overview := _street_position(Vector3(0, 0, -0.288))
	_marker(overview, Vector3(0.49, 0.018, 0.49), Color("#668b99"))
	_route_map.overview = overview
	$"../HUD".add_child(_route_map)


func _prepare_coverage_font() -> void:
	if _job != null:
		return
	_coverage_warmup_attempt += 1
	var attempt := _coverage_warmup_attempt
	var tree := get_tree()
	var street := get_parent()
	var remaining := COVERAGE_WARMUP_DELAY_TICKS
	# Leave the first boarding frames free of the existing font worker.
	# Do not wait for it at the survey prompt, nor let an old attempt
	# start it when the player leaves or switches to another approach.
	while remaining > 0:
		await tree.physics_frame
		if not is_instance_valid(street) or not is_inside_tree() or _job != null \
				or attempt != _coverage_warmup_attempt:
			return
		if not _car.occupied and not street.is_entering_survey_car():
			return
		if not tree.paused:
			remaining -= 1
	_hud.prepare_coverage_font()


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
				_job.capture_saved.connect(_confirm_saved_capture)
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


func _confirm_saved_capture(_observation_count: int) -> void:
	_car.confirm_saved_exposure()
	if DisplayServer.get_name() != "headless":
		_shutter.play()


func _shutter_click() -> AudioStreamWAV:
	if _confirmation_pcm.is_empty():
		var length := roundi(CONFIRM_SAMPLE_RATE * 0.10)
		var samples := PackedByteArray()
		samples.resize(length * 2)
		var rng := RandomNumberGenerator.new()
		rng.seed = 9307
		var previous := 0.0
		for index in length:
			var t := float(index) / CONFIRM_SAMPLE_RATE
			var noise := rng.randf_range(-1.0, 1.0)
			var edge := (noise - previous) * 0.5
			previous = noise
			var first := exp(-t * 170.0) * minf(1.0, t * 1600.0)
			var tail := t - 0.036
			var second := 0.50 * exp(-maxf(tail, 0.0) * 140.0) * clampf(tail * 1600.0, 0.0, 1.0)
			var sample := (0.50 * edge + 0.46 * sin(TAU * 1150.0 * t)) * (first + second)
			samples.encode_s16(index * 2, roundi(sample * 32767.0))
		_confirmation_pcm = samples
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = CONFIRM_SAMPLE_RATE
	wave.data = _confirmation_pcm
	return wave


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
	_hud.show_status(message)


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
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)


# Static, non-colliding visual cues of the same size and finish share
# an instanced render batch. The original positions, mesh dimensions,
# map markers, colors, and shadow policy are unchanged.
func _marker_batch(label: String, centers: Array[Vector3], size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = centers.size()
	var bounds := AABB(centers[0] - size * 0.5, size)
	var poses := _marker_transforms(centers)
	for i in centers.size():
		instances.set_instance_transform(i, poses[i])
		bounds = bounds.merge(AABB(centers[i] - size * 0.5, size))
	instances.custom_aabb = bounds
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = instances
	batch.material_override = paint
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)


static func _marker_transforms(centers: Array[Vector3]) -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for center in centers:
		poses.append(Transform3D(Basis.IDENTITY, center))
	return poses
