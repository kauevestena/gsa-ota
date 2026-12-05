extends SceneTree
## Tests acquisition and settlement at known street viewpoints. The separate
## street smoke exercises real motion; this test positions a stopped car.

const Survey = preload("res://street/street_survey.gd")
const SurveyCar = preload("res://street/survey_car.gd")

var _car: SurveyCar
var _status: Label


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
	for east in [-3.0, -1.5, 0.0, 1.5, 3.0]:
		await _capture_at(east, 10.0)
	await _tap(KEY_Q)
	if not _expect("6/12") or not _expect("Coverage incomplete"):
		return
	await _tap(KEY_ENTER)
	if not _expect("Delivery refused"):
		return
	await _capture_at(0.0, 0.0)
	if not _expect("12/12") or not _expect("0.030 m"):
		return
	await _tap(KEY_ENTER)
	if not _expect("Delivery accepted") or not _expect("400 Coords"):
		return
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


func _enter_street_car() -> void:
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	_car = current_scene.get_node("SurveyCar")
	_status = current_scene.get_node("HUD/StreetSurveyStatus")
	await _tap(KEY_E)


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
