extends SceneTree

const StatusCard = preload("res://street/survey_status_card.gd")
const BoardingWait = preload("res://tests/boarding_wait.gd")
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
var _probe_label := ""
var _probe_prev := 0
var _probe_wall: Dictionary = {}
var _probe_font_thread: Thread
var _probe_arm_start := 0
var _probe_f_wait_ms := 0.0

func _probe_frame() -> void:
	var now := Time.get_ticks_usec()
	if _probe_prev!=0 and not _probe_label.is_empty():
		if not _probe_wall.has(_probe_label):
			_probe_wall[_probe_label]=PackedInt32Array()
		_probe_wall[_probe_label].append(now-_probe_prev)
	_probe_prev=now

static func _probe_font(ts: TextServer, fonts: Array[RID]) -> int:
	var start := Time.get_ticks_usec()
	var rid := ts.create_shaped_text(TextServer.DIRECTION_LTR)
	var ok := ts.shaped_text_add_string(rid, "□■", fonts, 15)
	var extent := ts.shaped_text_get_size(rid)
	ts.free_rid(rid)
	return Time.get_ticks_usec()-start if ok and extent.x>0.0 else -1

func _probe_publish() -> void:
	for label in _probe_wall:
		var a: PackedInt32Array = _probe_wall[label]
		a.sort()
		print("GSA_PERF_PRIVATE ",JSON.stringify({"phase":label,"n":a.size(),
			"p50_us":a[int((a.size()-1)*0.50)],"p95_us":a[int((a.size()-1)*0.95)],"max_us":a[-1]}))
	if _probe_font_thread!=null:
		print("GSA_PERF_PRIVATE worker_elapsed_us=", _probe_font_thread.wait_to_finish())

var _controls: Dictionary[Key, bool] = {}
var _distance_m := 0.0
var _min_curb_gap_m := INF
var _review_route := false
var _glance_frames := OS.get_environment("GSA_OTA_CAPTURE_REVIEW_DIR")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var test_root := OS.get_environment("GSA_OTA_TEST_DATA")
	if test_root.is_empty() or test_root != OS.get_environment("XDG_DATA_HOME") \
			or not FileAccess.file_exists(test_root.path_join(".ota-depot-test-marker")):
		_fail("Use the verifier to run this route with isolated saves")
		return
	_review_route = "--review-route" in OS.get_cmdline_user_args()
	process_frame.connect(_probe_frame)
	_probe_label = "title"
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if _review_route:
		_review_marker("Title")
		await _hold(55)
	var car: SurveyCar = await _enter_car()
	_probe_label = "first-survey"
	if not car.occupied:
		_fail("Could not enter the car")
		return
	var status: StatusCard = current_scene.get_node("HUD/StreetSurveyStatus")
	var seated_legs := _driver_leg_poses(car)
	print("GSA_PERF_PRIVATE worker_pending_at_f=",_probe_font_thread!=null and _probe_font_thread.is_alive())
	var first_f := Time.get_ticks_usec()
	await _tap(KEY_F)
	print("GSA_PERF_PRIVATE first_f_keyboard_us=",Time.get_ticks_usec()-first_f)
	_probe_label = "driving"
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
		if not _check_west_curb_clearance(car):
			return
		_review_marker("Brake and capture: amber survey mark")
		var first_review_capture := _review_route and target == NEAR_VIEWS[0]
		var compare_glance := first_review_capture and not _glance_frames.is_empty()
		if compare_glance and not await _capture_driver_profile(car, "street-saved-shot-before.png"):
			return
		if target==NEAR_VIEWS[0]:
			_probe_label = "first-capture"
		await _tap(KEY_C)
		_probe_label = "driving"
		if not _expect(status, ["image observation(s) saved."]):
			return
		if first_review_capture:
			await _hold(6)
			if car._driver._head_pivot.rotation.x > -0.09:
				_fail("Saved image did not produce a dashboard glance in the driven route")
				return
			if compare_glance:
				if not await _capture_driver_profile(car, "street-saved-shot-confirmed.png"):
					return
				print("GSA_OTA_DRIVEN_CAPTURE_GLANCE_RENDERED")
			print("GSA_OTA_DRIVEN_CAPTURE_GLANCE_PASS")
		if seated_legs != _driver_leg_poses(car):
			_fail("A capture reset the driver’s fixed lower pose")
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
	# Finish braking and release the forward key before steering in reverse.
	# Otherwise positive speed can initially steer the opposite way.
	await _stop()
	for target: Vector2 in REVERSE_TO_OVERVIEW:
		if not await _drive_or_fail(car, target, true, true):
			return
	await _stop()
	if not _check_west_curb_clearance(car):
		return
	if absf(car.speed) > 0.1 or _distance_m < 40.0:
		_fail("Expected to stop after driving at least 40 m")
		return
	if seated_legs != _driver_leg_poses(car):
		_fail("The driver’s lower pose changed after the driven reverse route")
		return
	print("GSA_OTA_DRIVER_FIXED_LOWER_RIG_PASS")
	_review_marker("Brake and capture: blue overview mark")
	await _tap(KEY_C)
	if not _expect(status, ["12/12", "0.030 m", "0 Coords"]):
		return
	await _tap(KEY_ENTER)
	if _expect(status, ["Delivery accepted", "400 Coords"]):
		if _review_route:
			_review_marker("12/12 m²; delivery accepted")
			await _hold(120)
			_review_marker("Return to the title")
			_key(KEY_ESCAPE, true)
			await scene_changed
			_key(KEY_ESCAPE, false)
			# Let Movie Maker mix the stopped audio streams before it closes.
			await _hold(18)
		print("Survey completed after %.1f m driven under keyboard control." % _distance_m)
		print("Smallest stopped vehicle-to-curb clearance: %.3f m." % _min_curb_gap_m)
		print("GSA_OTA_DRIVEN_SURVEY_DELIVERED")
		_probe_publish()
		quit()


func _driver_leg_poses(car: SurveyCar) -> Array:
	var lower := []
	for side in 2:
		var driver = car._driver
		lower.append_array([driver._hips[side].transform, driver._knees[side].transform,
			driver._ankles[side].transform, driver._trouser_rigs[side].get_bone_pose(1),
			driver._trouser_rigs[side].get_bone_pose(2)])
	return lower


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
	_probe_label = "boarding"
	if OS.get_environment("GSA_PRIVATE_WARM_FONT")=="1":
		var f := ThemeDB.get_default_theme().get_font("font","Label")
		_probe_font_thread=Thread.new()
		var err := _probe_font_thread.start(_probe_font.bind(TextServerManager.get_primary_interface(),f.get_rids()),Thread.PRIORITY_LOW)
		if err!=OK:
			_fail("font worker did not start")
			return null
	await _tap(KEY_E)
	var car: SurveyCar = current_scene.get_node("SurveyCar")
	if not await BoardingWait.until_seated(self, car):
		_fail("Could not enter the survey car")
	return car


func _capture_driver_profile(car: SurveyCar, filename: String) -> bool:
	# Use a second camera for the real keyboard-captured exposure. The
	# ordinary route camera never leaves the player or loses a frame.
	var view := SubViewport.new()
	view.world_3d = current_scene.get_viewport().world_3d
	view.size = Vector2i(720, 405)
	root.add_child(view)
	var profile := Camera3D.new()
	view.add_child(profile)
	profile.global_position = car.to_global(Vector3(0.24, 0.62, -0.54))
	profile.look_at(car.to_global(Vector3(-0.31, 0.48, -0.12)))
	profile.fov = 49.0
	profile.make_current()
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var shot := view.get_texture().get_image()
	view.queue_free()
	if shot == null or shot.is_empty() or shot.save_png(_glance_frames.path_join(filename)) != OK:
		_fail("Could not save the driver’s capture confirmation")
		return false
	return true


func _review_marker(label: String) -> void:
	if _review_route:
		print("Review route +%.2f s: %s" % [Engine.get_physics_frames() / 60.0, label])


func _hold(frames: int) -> void:
	for frame in frames:
		await physics_frame


func _check_west_curb_clearance(car: SurveyCar) -> bool:
	var inner: MeshInstance3D = current_scene.get_node("BlockSidewalk")
	var outer: MeshInstance3D = current_scene.get_node("WestOuterSidewalk")
	var inner_edge := inner.global_position.x + inner.get_aabb().position.x
	var outer_edge := outer.global_position.x + outer.get_aabb().end.x
	# Include the wheels and bumpers, not just the floor collision shape.
	for x in [-0.95, 0.95]:
		for z in [-2.0, 2.0]:
			var corner := car.to_global(Vector3(x, 0.0, z))
			var gap := minf(corner.x - outer_edge, inner_edge - corner.x)
			_min_curb_gap_m = minf(_min_curb_gap_m, gap)
			if gap < 0.06:
				_fail("Survey car extends past a west curb at %s; road limits %.2f to %.2f" %
					[corner, outer_edge, inner_edge])
				return false
	# The pedestrians interpolate these straight lanes. Checking both endpoints
	# keeps their full walking widths behind the curbs for the entire path.
	for pedestrian in current_scene.get_node("Pedestrians").get_children():
		for endpoint: Vector3 in [pedestrian.start, pedestrian.finish]:
			if endpoint.x >= 0.0:
				continue
			if endpoint.x - 0.32 < inner_edge and endpoint.x + 0.32 > outer_edge:
				_fail("West walking lane intrudes on the survey road at %s" % endpoint)
				return false
	return true


func _drive_or_fail(car: SurveyCar, target: Vector2, precision := false,
		reverse := false) -> bool:
	if await _drive_toward(car, target, precision, reverse):
		return true
	_fail("Could not reach %s from %s" % [target, car.position])
	return false


func _expect(status: StatusCard, expected: Array[String]) -> bool:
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
	_key(KEY_W if reverse else KEY_S, false)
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
