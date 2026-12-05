extends SceneTree
## Reaches the painted survey views through driving inputs, with no car pose writes.

const SurveyCar = preload("res://street/survey_car.gd")
const REVIEW_LOOP = preload("res://tests/drive_loop_smoke.gd").ROUTE

const APPROACH := [Vector2(-19, 12), Vector2(-16, 6.5)]
const NEAR_VIEWS := [
	Vector2(-15.84, 3.65), Vector2(-15.84, 2.15), Vector2(-15.84, 0.65),
	Vector2(-15.84, -0.85), Vector2(-15.84, -2.35),
]
const CROSS_STREET := [Vector2(-19, -6), Vector2(-24.8, -11), Vector2(-25.84, -14)]
const REVERSE_TO_OVERVIEW := [Vector2(-25.84, -8), Vector2(-25.84, -3), Vector2(-25.84, 1.35)]
var _controls: Dictionary[Key, bool] = {}
var _distance_m := 0.0
var _review_route := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var test_root := OS.get_environment("GSA_OTA_TEST_DATA")
	if test_root.is_empty() or test_root != OS.get_environment("XDG_DATA_HOME") \
			or not FileAccess.file_exists(test_root.path_join(".ota-depot-test-marker")):
		_fail("Use the verifier to run this route with isolated saves")
		return
	_review_route = "--review-route" in OS.get_cmdline_user_args()
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if _review_route:
		_review_marker("Title")
		await _hold(55)
	var car: SurveyCar = await _enter_car()
	if not car.occupied:
		_fail("Could not enter the car")
		return
	var status: Label = current_scene.get_node("HUD/StreetSurveyStatus")
	await _tap(KEY_F)
	if "--resume-only" in OS.get_cmdline_user_args():
		if not _expect(status, ["Survey restored", "12/12", "400 Coords"]):
			return
		await _tap(KEY_ENTER)
		if _expect(status, ["Already delivered", "400 Coords"]):
			print("GSA_OTA_DRIVEN_SURVEY_RESTORED")
			quit()
		return
	if _review_route:
		_review_marker("Enter survey car; start four-corner loop")
		await _hold(30)
		for target: Vector2 in REVIEW_LOOP:
			if not await _drive_or_fail(car, target):
				return
		_review_marker("Finish loop; approach the amber survey marks")
	for target: Vector2 in APPROACH:
		if not await _drive_or_fail(car, target):
			return
	for target: Vector2 in NEAR_VIEWS:
		if not await _drive_or_fail(car, target, true):
			return
		await _stop()
		_review_marker("Brake and capture: amber survey mark")
		await _tap(KEY_C)
		if not _expect(status, ["image observation(s) saved."]):
			return
	await _tap(KEY_Q)
	if not _expect(status, ["6/12", "Coverage incomplete", "0 Coords"]):
		return
	await _tap(KEY_ENTER)
	if not _expect(status, ["Delivery refused", "0 Coords"]):
		return
	if _review_route:
		_review_marker("6/12 m²; delivery refused. Recollect from across the street")
		await _hold(90)
	for target: Vector2 in CROSS_STREET:
		if not await _drive_or_fail(car, target):
			return
	for target: Vector2 in REVERSE_TO_OVERVIEW:
		if not await _drive_or_fail(car, target, true, true):
			return
	await _stop()
	if absf(car.speed) > 0.1 or _distance_m < 40.0:
		_fail("Expected to stop after driving at least 40 m")
		return
	_review_marker("Brake and capture: blue overview mark")
	await _tap(KEY_C)
	if not _expect(status, ["12/12", "0.030 m", "0 Coords"]):
		return
	await _tap(KEY_ENTER)
	if _expect(status, ["Delivery accepted", "400 Coords"]):
		if _review_route:
			_review_marker("12/12 m²; delivery accepted")
			await _hold(120)
		print("Survey completed after %.1f m driven under keyboard control." % _distance_m)
		print("GSA_OTA_DRIVEN_SURVEY_DELIVERED")
		quit()


func _enter_car() -> SurveyCar:
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	if _review_route:
		_review_marker("Street entry; walk toward the car")
		var walker: Node3D = current_scene.get_node("Walker")
		var start := walker.position
		_key(KEY_A, true)
		_key(KEY_W, true)
		await _hold(18)
		_key(KEY_A, false)
		_key(KEY_W, false)
		if walker.position.distance_to(start) < 0.5:
			_fail("Couldn't walk toward the car")
		await _hold(28)
	await _tap(KEY_E)
	return current_scene.get_node("SurveyCar")


func _review_marker(label: String) -> void:
	if _review_route:
		print("Review route +%.2f s: %s" % [Engine.get_physics_frames() / 60.0, label])


func _hold(frames: int) -> void:
	for frame in frames:
		await physics_frame


func _drive_or_fail(car: SurveyCar, target: Vector2, precision := false,
		reverse := false) -> bool:
	if await _drive_toward(car, target, precision, reverse):
		return true
	_fail("Could not reach %s from %s" % [target, car.position])
	return false


func _expect(status: Label, expected: Array[String]) -> bool:
	for fragment in expected:
		if not fragment in status.text:
			_fail("Expected '%s' in the survey HUD, found '%s'" % [fragment, status.text])
			return false
	return true


func _tap(key: Key) -> void:
	_key(key, true)
	for frame in range(3):
		await physics_frame
	_key(key, false)
	await process_frame


func _stop() -> void:
	for key: Key in [KEY_W, KEY_S, KEY_A, KEY_D]:
		_key(key, false)
	_key(KEY_SPACE, true)
	for frame in range(30):
		await physics_frame
	_key(KEY_SPACE, false)


func _drive_toward(car: SurveyCar, target: Vector2, precision := false, reverse := false) -> bool:
	for frame in range(720):
		var displacement := target - Vector2(car.position.x, car.position.z)
		if displacement.length_squared() < (0.075 if precision else 2.56):
			return true
		var angle := atan2(displacement.x, displacement.y) if reverse else atan2(-displacement.x, -displacement.y)
		var error := angle_difference(car.rotation.y, angle)
		_key(KEY_A, error < -0.08 if reverse else error > 0.08)
		_key(KEY_D, error > 0.08 if reverse else error < -0.08)
		var limit := clampf(displacement.length() * 1.3, 0.7, 2.6) if precision else (3.0 if absf(error) > 0.22 else 5.0)
		_key(KEY_S if reverse else KEY_W, absf(car.speed) < limit)
		_key(KEY_SPACE, absf(car.speed) > limit + 0.55)
		var previous := car.position
		await physics_frame
		_distance_m += car.position.distance_to(previous)
	return false


func _key(code: Key, pressed: bool) -> void:
	if _controls.get(code, false) == pressed:
		return
	_controls[code] = pressed
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
