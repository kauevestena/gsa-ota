extends SceneTree

const StatusCard = preload("res://street/survey_status_card.gd")
const BoardingWait = preload("res://tests/boarding_wait.gd")
## Tests acquisition and settlement at known street viewpoints. The separate
## street smoke exercises real motion; this test positions a stopped car.

const Survey = preload("res://street/street_survey.gd")
const SurveyCar = preload("res://street/survey_car.gd")

var _car: SurveyCar
var _status: StatusCard
var _confirmed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var test_root := OS.get_environment("GSA_OTA_TEST_DATA")
	if test_root.is_empty() or test_root != OS.get_environment("XDG_DATA_HOME") \
			or not FileAccess.file_exists(test_root.path_join(".ota-depot-test-marker")):
		_fail("Use the verifier to run the street survey with isolated saves")
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	await _enter_street_car()
	if not _expect("F  Accept"):
		return
	await _tap(KEY_F)
	var survey: Survey = current_scene.get_node("StreetSurvey")
	var click: AudioStreamPlayer = survey.get_node("SurveyShutter")
	if click.stream == null or click.stream.get_length() <= 0.0:
		_fail("Saved exposures have no shutter audio")
		return
	survey._job.capture_saved.connect(_remember_capture)
	await _capture_at(0.0, 45.0)
	if not _expect("No image accepted") or _confirmed != 0 or not _pose_neutral():
		_fail("A rejected exposure signalled that observations were saved")
		return
	var obstacle := ProjectSettings.globalize_path(Survey.SLOT)
	if DirAccess.make_dir_absolute(obstacle) != OK:
		_fail("Could not set up disposable survey write rejection")
		return
	await _capture_at(-3.0, 10.0)
	var cleared := DirAccess.remove_absolute(obstacle)
	if cleared != OK or not _expect("Capture could not be saved") or _confirmed != 0 or not _pose_neutral():
		_fail("An unsaved exposure signalled that observations were saved")
		return
	await _capture_at(-3.0, 10.0)
	for step in 8:
		await physics_frame
	if not _verify_saved_glance():
		return
	for step in 36:
		await physics_frame
	if not _pose_neutral():
		_fail("The surveyor did not look up again after a saved image")
		return
	for east in [-1.5, 0.0, 1.5, 3.0]:
		await _capture_at(east, 10.0)
	if _confirmed != 5:
		_fail("Each accepted exposure should signal once, not once per observation")
		return
	await _tap(KEY_Q)
	if not _expect("6/12") or not _expect("Coverage incomplete"):
		return
	await _tap(KEY_ENTER)
	if not _expect("Delivery refused"):
		return
	await _capture_at(0.0, 0.0)
	if not _expect("12/12") or not _expect("0.030 m"):
		return
	# Force the final atomic rename to fail without touching an ordinary save.
	var protected := obstacle + ".rollback-witness"
	var saved_bytes := FileAccess.get_file_as_bytes(Survey.SLOT)
	var unsettled := survey._job.inspect()
	if saved_bytes.is_empty() or DirAccess.rename_absolute(obstacle, protected) != OK \
			or DirAccess.make_dir_absolute(obstacle) != OK:
		_fail("Could not set up disposable delivery write rejection")
		return
	await _tap(KEY_ENTER)
	if DirAccess.remove_absolute(obstacle) != OK or DirAccess.rename_absolute(protected, obstacle) != OK:
		_fail("Could not clear disposable delivery write rejection")
		return
	if not _expect("Delivery could not be saved") or not _expect("0 Coords") \
			or not _expect("12/12") or survey._job.inspect() != unsettled \
			or FileAccess.get_file_as_bytes(Survey.SLOT) != saved_bytes or _confirmed != 6:
		_fail("Failed delivery changed the survey, recorded balance, or saved exposures")
		return
	print("GSA_OTA_STREET_DELIVERY_ROLLBACK_PASS")
	await _tap(KEY_ENTER)
	if not _expect("Delivery accepted") or not _expect("400 Coords"):
		return
	for step in 36:
		await physics_frame
	await _tap(KEY_C)
	if not _expect("already delivered") or _confirmed != 6 or not _pose_neutral():
		_fail("An exposure signalled after contract settlement")
		return
	print("GSA_OTA_SHUTTER_CONFIRMS_SAVED_EXPOSURE")
	print("GSA_OTA_SAVED_SHOT_GLANCE_PASS")
	_send(KEY_ESCAPE, true)
	await scene_changed
	_send(KEY_ESCAPE, false)
	await _enter_street_car()
	await _tap(KEY_F)
	if not _expect("Survey restored") or not _expect("400 Coords"):
		return
	await _tap(KEY_ENTER)
	if not _expect("Already delivered") or not _expect("400 Coords"):
		return
	print("GSA_OTA_STREET_SURVEY_DELIVERED")
	quit()


func _pose_neutral() -> bool:
	return absf(_car._driver._head_pivot.rotation.x - 0.04) < 0.0001 and \
		_car._capture_gesture_age >= SurveyCar.CAPTURE_GESTURE_SECONDS


func _verify_saved_glance() -> bool:
	if _car._driver._head_pivot.rotation.x > -0.09 or _confirmed != 1:
		_fail("The first persisted exposure did not produce a brief dashboard glance")
		return false
	for side in 2:
		var grip: Vector3 = SurveyCar.WHEEL_LEFT if side == 0 else SurveyCar.WHEEL_RIGHT
		if _car._driver.wheel_palm_position(side).distance_to(_car._wheel.to_global(grip)) > 0.004:
			_fail("The saved exposure gesture broke the wheel grip")
			return false
	var hat := _car._driver._head_pivot.get_node("Headwear")
	for piece: MeshInstance3D in hat.find_children("*", "MeshInstance3D", true, false):
		for vertex in piece.mesh.get_faces():
			if _car.to_local(piece.to_global(vertex)).y > 0.6955:
				_fail("The dashboard glance pushed the hat into the cabin roof")
				return false
	return true


func _remember_capture(observation_count: int) -> void:
	if observation_count > 0:
		_confirmed += 1


func _enter_street_car() -> void:
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	_car = current_scene.get_node("SurveyCar")
	_status = current_scene.get_node("HUD/StreetSurveyStatus")
	await _tap(KEY_E)
	if not await BoardingWait.until_seated(self, _car):
		_fail("Could not enter the survey car")


func _capture_at(east: float, north: float) -> void:
	_car.rotation = Vector3.ZERO
	var ground_at_mount := Survey.STREET_ORIGIN + Vector3(north, 0, east)
	_car.position = Vector3(ground_at_mount.x, 0.67, ground_at_mount.z) \
		- Vector3(SurveyCar.SURVEY_MOUNT.x, 0, SurveyCar.SURVEY_MOUNT.z)
	for step in range(8):
		await physics_frame
	await _tap(KEY_C)


func _tap(code: Key) -> void:
	_send(code, true)
	for step in range(3):
		await physics_frame
	_send(code, false)
	await process_frame


func _send(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _expect(fragment: String) -> bool:
	if fragment in _status.text:
		return true
	_fail("Expected '%s' in the street survey HUD, found '%s'" % [fragment, _status.text])
	return false


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
