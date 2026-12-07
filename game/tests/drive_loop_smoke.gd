extends SceneTree

const BoardingWait = preload("res://tests/boarding_wait.gd")
## Follows the public road loop using normal steering, throttle and brake inputs.

const SurveyCar = preload("res://street/survey_car.gd")

const ROUTE := [
	Vector2(-19, 12), Vector2(-19, -18), Vector2(-18, -23), Vector2(-14, -25),
	Vector2(14, -25), Vector2(18, -23), Vector2(19, -18), Vector2(19, 18),
	Vector2(18, 23), Vector2(14, 25), Vector2(-14, 25), Vector2(-18, 23),
	Vector2(-19, 18), Vector2(-19, 12),
]

var _controls: Dictionary[Key, bool] = {}
var _distance_m := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var car: SurveyCar = current_scene.get_node("SurveyCar")
	_key(KEY_E, true)
	for frame in range(4):
		await physics_frame
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, car):
		_fail("Could not enter the car")
		return
	for target: Vector2 in ROUTE:
		if not await _drive_toward(car, target):
			_fail("Could not reach %s from %s" % [target, car.position])
			return
	_key(KEY_W, false)
	_key(KEY_A, false)
	_key(KEY_D, false)
	_key(KEY_SPACE, true)
	for frame in range(60):
		await physics_frame
	_key(KEY_SPACE, false)
	if absf(car.speed) > 0.1:
		_fail("Car did not stop after the loop")
		return
	_key(KEY_ESCAPE, true)
	await scene_changed
	_key(KEY_ESCAPE, false)
	print("Street loop travelled %.1f m via keyboard input." % _distance_m)
	print("GSA_OTA_STREET_LOOP_COMPLETE")
	quit()


func _drive_toward(car: SurveyCar, target: Vector2) -> bool:
	for frame in range(720):
		var displacement := target - Vector2(car.position.x, car.position.z)
		if displacement.length_squared() < 5.76:
			return true
		var angle := atan2(-displacement.x, -displacement.y)
		var error := angle_difference(car.rotation.y, angle)
		_key(KEY_A, error > 0.08)
		_key(KEY_D, error < -0.08)
		var limit := 4.8 if absf(error) > 0.22 else 7.1
		_key(KEY_W, car.speed < limit)
		_key(KEY_SPACE, car.speed > limit + 0.8)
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
