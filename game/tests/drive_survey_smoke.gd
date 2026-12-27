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
var _controls: Dictionary[Key, bool] = {}
var _distance_m := 0.0
var _min_curb_gap_m := INF
var _review_route := false
# Opt-in measurement on the real rendered path. Keep frame callbacks and
# allocations completely out of ordinary CI/review runs.
var _native_profile := false
var _profile_phase := "entry"
var _profile_last_us := 0
var _profile_warmup := 6
var _profile_frames: Dictionary = {}
var _profile_input_us: Dictionary = {}
# Cold scene transition and first rendered Street frame are separate
# from the key tap that may overlap them.
var _profile_entry_start_us := 0
var _profile_scene_ready_us := 0
var _profile_first_street_draw_us := 0
var _profile_entry_tap_start_us := 0
var _profile_entry_tap_finish_us := 0
var _profile_car: SurveyCar
var _profile_board_start_tick := -1
var _profile_occupied_seen_us := 0
var _profile_occupied_tick := -1
var _profile_occupied_draw_us := 0
# Engine-start monotonic timestamps and first accepted survey actions.
# The HUD status is observed; a mere F/C tap cannot qualify.
var _profile_title_draw_us := 0
var _profile_status: StatusCard
var _profile_action_marks := {"F": [], "C": []}
const ACTION_TEXT := {"F": "Survey the three panels.", "C": "image observation(s) saved."}
# Adjacent draw intervals are retained across phase boundaries only for
# the cold witness; the existing steady histograms remain unchanged.
var _profile_adjacent_draw_us := 0
var _profile_route_max_us := 0
var _profile_cold_remaining := 0
var _profile_cold_drive: Array[Dictionary] = []


const PROFILE_PHASE_WARMUP := 6
var _glance_frames := OS.get_environment("GSA_OTA_CAPTURE_REVIEW_DIR")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var test_root := OS.get_environment("GSA_OTA_TEST_DATA")
	if test_root.is_empty() or test_root != OS.get_environment("XDG_DATA_HOME") \
			or not FileAccess.file_exists(test_root.path_join(".ota-depot-test-marker")):
		_fail("Use the verifier to run this route with isolated saves")
		return
	if "--action-milestone-self-test" in OS.get_cmdline_user_args():
		_profile_action_self_test()
		return
	if "--profile-meter-self-test" in OS.get_cmdline_user_args():
		_profile_meter_self_test()
		return
	_review_route = "--review-route" in OS.get_cmdline_user_args()
	_native_profile = "--native-profile" in OS.get_cmdline_user_args()
	if _native_profile:
		if _review_route or "--resume-only" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
			return _fail("Native profile requires an ordinary rendered fresh-save route")
		RenderingServer.frame_post_draw.connect(_profile_draw)
		scene_changed.connect(_profile_scene_change)
		physics_frame.connect(_profile_physics)

	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if _review_route:
		_review_marker("Title")
		await _hold(55)
	var car: SurveyCar = await _enter_car()
	if car == null or not car.occupied:
		_fail("Could not enter the car")
		return
	var status: StatusCard = current_scene.get_node("HUD/StreetSurveyStatus")
	if _native_profile:
		_profile_status = status
	var seated_legs := _driver_leg_poses(car)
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
		if not _check_west_curb_clearance(car):
			return
		_review_marker("Brake and capture: amber survey mark")
		var first_review_capture := _review_route and target == NEAR_VIEWS[0]
		var compare_glance := first_review_capture and not _glance_frames.is_empty()
		if compare_glance and not await _capture_driver_profile(car, "street-saved-shot-before.png"):
			return
		await _tap(KEY_C)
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
		if _native_profile:
			RenderingServer.frame_post_draw.disconnect(_profile_draw)
			scene_changed.disconnect(_profile_scene_change)
			physics_frame.disconnect(_profile_physics)
			if not _print_profile():
				return _fail("Incomplete native route profile")
			change_scene_to_file("res://Title.tscn")
			await scene_changed
			await _hold(18)
			# Allow the stopped audio resources to leave the native mixer.
			var until := Time.get_ticks_msec() + maxi(40, ceili(AudioServer.get_output_latency() * 2000.0))
			while Time.get_ticks_msec() < until:
				OS.delay_msec(4)
				await process_frame
		print("GSA_OTA_DRIVEN_SURVEY_DELIVERED")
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
	if _native_profile:
		if not current_scene.get_node("Center/Content/Street").has_focus():
			_fail("Native profile requires default keyboard focus")
			return null
		await _hold(30) # warm the title while keeping a cold Street entry
		_profile_entry_start_us = Time.get_ticks_usec()
		_profile_event("street_request", _profile_entry_start_us)
		_key(KEY_ENTER, true)
		await process_frame
		_key(KEY_ENTER, false)
		if current_scene == null or current_scene.scene_file_path == "res://Title.tscn":
			await scene_changed
	else:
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
	var started := 0
	if _native_profile:
		_profile_set_phase("input")
		started = Time.get_ticks_usec()
		if key == KEY_E:
			_profile_entry_tap_start_us = started
			_profile_board_start_tick = Engine.get_physics_frames()
		var name := OS.get_keycode_string(key)
		if _profile_action_marks.has(name) and _profile_action_marks[name].is_empty():
			# A preexisting matching HUD message cannot witness a new action.
			if not is_instance_valid(_profile_status) or ACTION_TEXT[name] in _profile_status.text:
				return _fail("Missing fresh initial action status")
			_profile_action_marks[name] = [started, 0, 0]
	_key(key, true)
	if _native_profile:
		_profile_observe_actions(Time.get_ticks_usec(), false)
	for frame in range(3):
		await physics_frame
	_key(key, false)
	await process_frame
	if _native_profile:
		if key == KEY_E:
			_profile_entry_tap_finish_us = Time.get_ticks_usec()
		var list: Array = _profile_input_us.get(OS.get_keycode_string(key), [])
		list.append(Time.get_ticks_usec() - started)
		_profile_input_us[OS.get_keycode_string(key)] = list
		_profile_set_phase("survey")


func _stop() -> void:
	for key: Key in [KEY_W, KEY_S, KEY_A, KEY_D]:
		_key(key, false)
	_key(KEY_SPACE, true)
	for frame in range(30):
		await physics_frame
	_key(KEY_SPACE, false)


func _drive_toward(car: SurveyCar, target: Vector2, precision := false, reverse := false) -> bool:
	if _native_profile:
		_profile_set_phase("drive")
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


func _profile_set_phase(value: String) -> void:
	_profile_phase = value
	_profile_last_us = 0
	_profile_warmup = PROFILE_PHASE_WARMUP if value == "drive" else 0
	_profile_cold_remaining = _profile_warmup
	if value == "drive":
		_profile_cold_drive.append({"count":0,"max_us":0})


func _profile_scene_change() -> void:
	if _profile_entry_start_us > 0 and _profile_scene_ready_us == 0 and current_scene != null \
			and current_scene.scene_file_path == "res://street/street.tscn":
		_profile_scene_ready_us = Time.get_ticks_usec()
		_profile_car = current_scene.get_node_or_null("SurveyCar") as SurveyCar


func _profile_observe_occupied(now: int) -> bool:
	if _profile_entry_tap_start_us == 0 or not is_instance_valid(_profile_car) or not _profile_car.occupied:
		return false
	if _profile_occupied_seen_us == 0:
		_profile_occupied_seen_us = now
		_profile_event("e_occupied", now)
		_profile_occupied_tick = Engine.get_physics_frames()
	return true


func _profile_physics() -> void:
	var now := Time.get_ticks_usec()
	_profile_observe_occupied(now)
	_profile_observe_actions(now, false)


func _profile_action_self_test() -> void:
	_profile_status = StatusCard.new()
	_profile_action_marks.F = [100, 0, 0]
	_profile_status.text = "F  Accept or resume facade survey"
	_profile_observe_actions(120, true)
	if _profile_action_marks.F != [100, 0, 0]:
		_profile_status.free()
		return _fail("A prompt was treated as acceptance")
	_profile_status.text = "Survey the three panels."
	_profile_observe_actions(150, false)
	_profile_observe_actions(180, true)
	_profile_observe_actions(200, true)
	_profile_action_marks.C = [250, 0, 0]
	_profile_status.text = "Save slot unavailable."
	_profile_observe_actions(270, true)
	if _profile_action_marks.C != [250, 0, 0]:
		_profile_status.free()
		return _fail("An unavailable save was treated as acceptance")
	_profile_status.text = "3 image observation(s) saved."
	_profile_observe_actions(290, false)
	_profile_observe_actions(340, true)
	_profile_status.free()
	if _profile_action_marks != {"F": [100, 150, 180], "C": [250, 290, 340]}:
		return _fail("Milestone meter lost first acceptance/presentation")
	print("GSA_OTA_ACTION_MILESTONE_WITNESS_PASS")
	quit()


# The native runner timestamps delivery of these diagnostic messages as
# an upper bound on process time; engine ticks remain the measurement.
func _profile_event(name: String, now: int) -> void:
	if _native_profile:
		print("GSA_OTA_NATIVE_ACTION_EVENT ", JSON.stringify([name, now]))


func _profile_observe_actions(now: int, presented: bool) -> void:
	if not is_instance_valid(_profile_status):
		return
	for name: String in _profile_action_marks:
		var marks: Array = _profile_action_marks[name]
		if marks.is_empty() or marks[2] > 0 or not ACTION_TEXT[name] in _profile_status.text:
			continue
		if marks[1] == 0:
			marks[1] = now
			_profile_event(name.to_lower() + "_accepted", now)
		if presented:
			marks[2] = now
			_profile_event(name.to_lower() + "_accepted_draw", now)


# Preserve the first six adjacent intervals per drive segment even
# when the first one crosses a phase boundary. This does not feed the
# existing warm-phase list or change the route.
func _profile_meter_self_test() -> void:
	_profile_set_phase("input")
	_profile_cold_draw(1000)
	_profile_set_phase("drive")
	# Known 140 ms interval crosses the phase reset; then five 28 ms
	# intervals and one out-of-window interval. None should enter the
	# steady histogram through this cold-only instrumentation.
	_profile_cold_draw(141000)
	for frame in range(1, 7):
		_profile_cold_draw(141000 + frame * 28000)
	if _profile_cold_drive != [{"count":6,"max_us":140000}] \
			or _profile_cold_remaining != 0 or _profile_route_max_us != 140000 \
			or not _profile_frames.is_empty():
		return _fail("Cold interval meter lost a phase-crossing hitch")
	print("GSA_OTA_PROFILE_COLD_INTERVAL_WITNESS_PASS")
	quit()


func _profile_cold_draw(now: int) -> void:
	if _profile_adjacent_draw_us > 0:
		var interval := now - _profile_adjacent_draw_us
		_profile_route_max_us = maxi(_profile_route_max_us, interval)
		if _profile_cold_remaining > 0 and not _profile_cold_drive.is_empty():
			var last: Dictionary = _profile_cold_drive.back()
			last["count"] += 1
			last["max_us"] = maxi(last["max_us"], interval)
			_profile_cold_remaining -= 1
	_profile_adjacent_draw_us = now


func _profile_draw() -> void:
	var now := Time.get_ticks_usec()
	_profile_cold_draw(now)
	if _profile_title_draw_us == 0 and current_scene != null and current_scene.scene_file_path == "res://Title.tscn":
		_profile_title_draw_us = now
		_profile_event("title_draw", now)
	_profile_observe_actions(now, true)
	if _profile_observe_occupied(now) and _profile_occupied_draw_us == 0:
		_profile_occupied_draw_us = now
		_profile_event("e_occupied_draw", now)
	if _profile_entry_start_us > 0 and _profile_first_street_draw_us == 0 and current_scene != null \
			and current_scene.scene_file_path == "res://street/street.tscn":
		_profile_first_street_draw_us = now
		_profile_event("street_draw", now)
	if _profile_last_us != 0 and _profile_warmup > 0:
		_profile_warmup -= 1
	elif _profile_last_us != 0:
		var list: Array = _profile_frames.get(_profile_phase, [])
		# Explicit bound; the ordinary route has far fewer frames.
		if list.size() < 16000:
			list.append(now - _profile_last_us)
			_profile_frames[_profile_phase] = list
	_profile_last_us = now


func _print_profile() -> bool:
	var drive: Array = _profile_frames.get("drive", [])
	if drive.size() < 100:
		return false
	if _profile_entry_start_us <= 0 or _profile_scene_ready_us < _profile_entry_start_us \
			or _profile_first_street_draw_us < _profile_scene_ready_us \
			or _profile_entry_tap_start_us < _profile_scene_ready_us \
			or _profile_entry_tap_finish_us < _profile_entry_tap_start_us \
			or _profile_occupied_seen_us < _profile_entry_tap_start_us \
			or _profile_occupied_draw_us < _profile_occupied_seen_us \
			or _profile_board_start_tick < 0 or _profile_occupied_tick < _profile_board_start_tick \
			or _profile_cold_drive.is_empty() or _profile_route_max_us <= 0:
		return false
	var f: Array = _profile_action_marks.F
	var c: Array = _profile_action_marks.C
	if _profile_title_draw_us <= 0 or _profile_title_draw_us > _profile_entry_start_us \
			or f.size() != 3 or c.size() != 3 or f[0] < _profile_occupied_seen_us \
			or f[1] < f[0] or f[2] < f[1] or c[0] < f[2] or c[1] < c[0] or c[2] < c[1]:
		return false
	var milestones := {"engine_to_title_draw_us": _profile_title_draw_us,
		"engine_to_street_request_us": _profile_entry_start_us,
		"street_request_to_first_draw_us": _profile_first_street_draw_us - _profile_entry_start_us,
		"street_request_to_first_e_occupied_us": _profile_occupied_seen_us - _profile_entry_start_us,
		"street_request_to_first_e_occupied_draw_us": _profile_occupied_draw_us - _profile_entry_start_us}
	for name: String in _profile_action_marks:
		var marks: Array = _profile_action_marks[name]
		var tag := name.to_lower()
		milestones["street_request_to_first_" + tag + "_accepted_us"] = marks[1] - _profile_entry_start_us
		milestones["street_request_to_first_" + tag + "_accepted_draw_us"] = marks[2] - _profile_entry_start_us
		milestones["first_" + tag + "_key_to_accepted_us"] = marks[1] - marks[0]
		milestones["first_" + tag + "_key_to_accepted_draw_us"] = marks[2] - marks[0]
	print("GSA_OTA_NATIVE_ACTION_MILESTONES ", JSON.stringify(milestones))
	var entry := {
		"enter_to_scene_ready_us": _profile_scene_ready_us - _profile_entry_start_us,
		"enter_to_first_street_draw_us": _profile_first_street_draw_us - _profile_entry_start_us,
		"scene_ready_to_first_draw_us": _profile_first_street_draw_us - _profile_scene_ready_us,
		"key_e_start_after_enter_us": _profile_entry_tap_start_us - _profile_entry_start_us,
		"key_e_end_after_enter_us": _profile_entry_tap_finish_us - _profile_entry_start_us,
		"key_e_to_first_observed_occupied_us": _profile_occupied_seen_us - _profile_entry_tap_start_us,
		"key_e_to_first_occupied_draw_us": _profile_occupied_draw_us - _profile_entry_tap_start_us,
		"boarding_simulated_physics_ticks": _profile_occupied_tick - _profile_board_start_tick,
		"first_draw_during_key_e_tap": _profile_first_street_draw_us >= _profile_entry_tap_start_us \
			and _profile_first_street_draw_us <= _profile_entry_tap_finish_us,
	}
	var cold_max := 0
	var cold_count := 0
	for segment in _profile_cold_drive:
		if segment["count"] < 0 or segment["count"] > PROFILE_PHASE_WARMUP:
			return false
		cold_count += segment["count"]
		cold_max = maxi(cold_max, segment["max_us"])
	if cold_count <= 0 or cold_max <= 0:
		return false
	var summary := {}
	for phase in _profile_frames:
		var list: Array = _profile_frames[phase].duplicate()
		list.sort()
		if list.is_empty() or list[0] <= 0:
			return false
		var median := (float(list[(list.size()-1)/2]) + float(list[list.size()/2])) * 0.5
		summary[phase] = {"count":list.size(),"median_us":median,"p95_us":list[ceili(0.95*list.size())-1]}
	print("GSA_OTA_NATIVE_ROUTE_PROFILE ",JSON.stringify({"frames":summary,"input_us":_profile_input_us,"cold_entry":entry,
		"first_six_drive_intervals":{"segments":_profile_cold_drive,"count":cold_count,"max_us":cold_max},
		"adjacent_route_max_us":_profile_route_max_us,
		"distance_m":_distance_m,"curb_m":_min_curb_gap_m,"viewport":[root.size.x,root.size.y],
		"renderer":RenderingServer.get_current_rendering_method(),"video_adapter":RenderingServer.get_video_adapter_name(),
		"drive_segment_warmup_intervals":PROFILE_PHASE_WARMUP,"simulated_fps":60,
		"input_scope":"elapsed entire three-physics-frame key tap, not presentation latency"}))
	return true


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
