extends SceneTree

const Census = preload("res://tests/private_park_render_census.gd")
const Rider = preload("res://campaign/park_sprint_bicycle.gd")
const Score = preload("res://campaign/park_sprint.gd")
const Records = preload("res://campaign/park_sprint_records.gd")
const ParkArt = preload("res://campaign/park_bicycle_visual.gd")
const Human = preload("res://street/street_human.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/park_sprint/controls.json"))
	if f.get("suite") != "park-sprint-controls/0.1.0" or \
			f.get("source_revision") != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4":
		_fail("Unexpected control fixture")
		return
	for c: Dictionary in f.ticks:
		var result := Rider.advance(c.initial, c.controls, c.dt_s, c.grip)
		for i in result.size():
			if absf(result[i] - c.expected[i]) > 1e-9:
				_fail(c.id + ": source bicycle tick changed")
				return
	print("GSA_OTA_PARK_SPRINT_BICYCLE_TICKS_PASS ", f.ticks.size())
	# Centered endpoints cannot turn a missed crossing into an accepted one.
	for direction: float in [-1.0, 1.0]:
		var report := Score.new()
		report.step(1.0, [-1.0, 0.0], [1.0, 0.0], "bicycle", 0.0, 0.0, false)
		report.step(1.0, [43.0, -6.6 + 6.6 * direction], [45.0, -6.6], "bicycle", 0.0, 0.0, false)
		var miss := report.missed_gate()
		if report.summary().state != "missed_gate" or miss.index != 1 \
				or absf(miss.offset - 3.3 * direction) > 1e-9 or miss.half_width != 2.05:
			_fail("Gate guidance was not taken at the crossing")
			return
		miss.offset = 0.0
		if absf(float(report.missed_gate().offset)) < 3.29:
			_fail("Gate guidance exposed score internals")
			return
	var test_root := OS.get_environment("GSA_OTA_TEST_DATA")
	if test_root.is_empty() or test_root != OS.get_environment("XDG_DATA_HOME") or \
			not FileAccess.file_exists(test_root.path_join(".ota-park-sprint-test-marker")) or \
			not ProjectSettings.globalize_path("user://").begins_with(test_root.path_join("godot/")):
		_fail("Use the verifier to run Park Sprint in isolated saves")
		return
	# Seed existing career and activity files, but never overwrite a
	# verifier fixture already placed there. Both must survive replay.
	for name: String in ["depot-quarter-survey.json", "park-records.cfg"]:
		var path := "user://" + name
		if not FileAccess.file_exists(path):
			var fseed := FileAccess.open(path, FileAccess.WRITE)
			if fseed == null:
				_fail("Couldn't seed the isolated save witness")
				return
			fseed.store_string("sprint should never modify " + name)
			fseed.close()
	var census := Census.new()
	root.size = Vector2i(960, 540)
	census.attach(self)
	var before := _user_files("user://")
	var record_probe := Records.new()
	if is_finite(record_probe.best("bicycle")):
		_fail("Use a clean directory for the Park Sprint records component")
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if root.gui_get_focus_owner().name != "Street":
		_fail("Park Sprint changed the default Title focus")
		return
	var entry: Button = current_scene.get_node("ParkSprint")
	entry.grab_focus()
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	for i in 12:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://campaign/park_sprint_preview.tscn":
			break
	await physics_frame
	var scene := current_scene
	if scene.scene_file_path != "res://campaign/park_sprint_preview.tscn":
		_fail("Park Sprint did not launch from Title")
		return
	for c: Dictionary in f.traces:
		if scene.rider.pose()[0] != -7.0 or scene.rider.score().state != "ready":
			_fail("Retry did not return to the grid")
			return
		var replay_tick := 0
		for command: Array in c.inputs:
			_key(KEY_W, command[1] == 1)
			_key(KEY_A, command[3] == 1)
			_key(KEY_D, command[3] == -1)
			_key(KEY_SPACE, command[2] == 1)
			for i in int(command[0]):
				await physics_frame
				var timed: Dictionary = scene.rider.score()
				census.phase = "%s/%s/gate-%d" % [c.id, timed.state, timed.gate]
				replay_tick += 1
				if replay_tick in [30, 90, 150, 240, 480, 720, 960, 1200, 1440, 1650]:
					census.sample_once("%s/tick-%d" % [c.id, replay_tick])
		for code in [KEY_A,KEY_D,KEY_W,KEY_SPACE]:
			_key(code, false)
		var result: Dictionary = scene.rider.score()
		if result.state != c.outcome.state or result.medal != c.outcome.medal or result.gate != c.outcome.gate \
				or absf(result.seconds - c.outcome.seconds) > 1e-7:
			_fail(c.id + ": keyboard path diverged " + str(result))
			return
		if result.state == "missed_gate":
			if not scene._status.text.contains("Gate 1: 4.55 m beyond north edge (±2.05 m)"):
				_fail("Keyboard miss did not explain the measured gate offset")
				return
		elif not scene.rider.missed_gate().is_empty() or scene._status.text.contains("beyond north edge"):
			_fail("Retry retained the prior missed-gate readout")
			return
		print("GSA_OTA_PARK_SPRINT_KEYBOARD_WITNESS ", c.id, " ", result)
		var persisted := record_probe.best("bicycle")
		if result.state == "finished":
			if not is_equal_approx(persisted, result.seconds) or not scene._status.text.contains("New personal best"):
				_fail("Qualifying finish did not preserve its exact separate best time")
				return
		elif is_finite(persisted):
			_fail("The missed gate created a best time")
			return
		census.phase = "settled-" + result.state
		var prior_os := OS.low_processor_usage_mode
		# The normal camera may still ease after the gold run. No rounded
		# yaw or elapsed clock may freeze it early.
		for tick in 540:
			if scene._results_idle_panel != null:
				break
			await physics_frame
		var idle = scene._results_idle_panel
		if idle == null or scene.rider.score() != result:
			_fail("The settled screen never reached its idle state or changed the result")
			return
		idle._enable_if_available() # Exercise the same lifecycle in the verifier.
		_key(KEY_A,true)
		await physics_frame
		await physics_frame
		_key(KEY_A,false)
		if scene._results_idle_panel != null or scene.rider.score() != result or OS.low_processor_usage_mode != prior_os:
			_fail("A result-screen control did not restore the renderer immediately")
			return
		_key(KEY_R, true)
		await physics_frame
		_key(KEY_R, false)
	# A fresh untimed grid waits without moving; the first pedal restores
	# the renderer. Braking to a stop after START must never idle.
	var prior_grid_os := OS.low_processor_usage_mode
	for i in 18:
		await physics_frame
	var grid_idle = scene._results_idle_panel
	if grid_idle == null or scene.rider.score().state != "ready" \
			or scene.rider.pose() != [Rider.GRID_EAST, 0.0, 0.0, 0.0]:
		_fail("The stopped untimed grid did not settle in place")
		return
	grid_idle._enable_if_available()
	_key(KEY_W, true)
	for i in 68:
		await physics_frame
		if i == 1 and (scene._results_idle_panel != null or OS.low_processor_usage_mode != prior_grid_os):
			_fail("The first pedal did not wake the grid")
			return
	_key(KEY_W, false)
	_key(KEY_SPACE, true)
	for i in 45:
		await physics_frame
	_key(KEY_SPACE, false)
	var stopped: Dictionary = scene.rider.score()
	if stopped.state != "riding" or scene.rider.pose()[3] != 0.0:
		_fail("Expected the bicycle to stop with the original clock active")
		return
	for i in 31:
		await physics_frame
	var live: Dictionary = scene.rider.score()
	if scene._results_idle_panel != null or OS.low_processor_usage_mode != prior_grid_os \
			or live.state != "riding" or live.samples - stopped.samples < 30:
		_fail("The time gate or reporting paused mid-sprint")
		return
	print("GSA_OTA_PARK_UNTIMED_START_IDLE_PASS")
	census.detach()
	census.publish()
	_key(KEY_ESCAPE, true)
	await scene_changed
	_key(KEY_ESCAPE, false)
	if current_scene.scene_file_path != "res://Title.tscn":
		_fail("Exit did not return to Title")
		return
	if before != _user_files("user://"):
		_fail("Park Sprint changed a file outside its separate record store")
		return
	print("GSA_OTA_PARK_SPRINT_CAREER_UNCHANGED_PASS")
	print("GSA_OTA_PARK_SPRINT_BEST_TIME_PASS")
	print("GSA_OTA_PARK_RESULTS_IDLE_LIFECYCLE_PASS 2")
	print("GSA_OTA_PARK_MISSED_CROSSING_READOUT_PASS")
	if not _verify_rider_counterlean():
		return
	print("GSA_OTA_PARK_SPRINT_KEYBOARD_PASS 2")
	quit()


func _user_files(path: String) -> Dictionary:
	var files := {}
	for name in DirAccess.get_files_at(path):
		files[path.path_join(name)] = FileAccess.get_sha256(path.path_join(name))
	for folder in DirAccess.get_directories_at(path):
		# Exclude engine caches and the dedicated sprint-record root.
		# The separate assertions above check that root's exact result.
		if path == "user://" and folder in ["logs", "shader_cache", "park-sprint-records"]:
			continue
		files.merge(_user_files(path.path_join(folder)))
	return files


func _verify_rider_counterlean() -> bool:
	var bike := ParkArt.new()
	root.add_child(bike)
	var pivot := Vector3.UP * Human.HIP_HEIGHT
	var seat_local := bike.to_local(bike._rider._body.to_global(pivot))
	var count := 0
	for bank: float in [-0.53, -0.31, -0.16, 0.0, 0.16, 0.31, 0.53]:
		for steer: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			for phase in 96:
				var distance := 2.42 * float(phase) / 96.0
				if not bike.pose(distance,steer,bank) or absf(bike._rider._body.rotation.z + 0.36 * bank) > 0.00001 \
						or absf(bike._rider._head_pivot.rotation.z + 0.20 * bank) > 0.00001 \
						or bike.to_local(bike._rider._body.to_global(pivot)).distance_to(seat_local) > 0.0001 \
						or absf(bike.rotation.z + bike._hen_head.rotation.z) > 0.00001:
					bike.queue_free()
					_fail("Rider counterlean changed the saddle or Gimbalina's compensated bank")
					return false
				for side in 2:
					var grip := bike._grips[side].global_position
					var boot := bike._pedals[side].to_global(Vector3(0, Human.SOLE_HEIGHT + 0.008, 0.058))
					if bike._rider.wheel_palm_position(side).distance_to(grip) > 0.0001 \
							or bike._rider._ankles[side].global_position.distance_to(boot) > 0.0001:
						bike.queue_free()
						_fail("Rider counterlean lost a hand or pedal contact")
						return false
				count += 1
	bike.queue_free()
	print("GSA_OTA_PARK_RIDER_COUNTERLEAN_PASS ", count)
	return true


func _key(key: Key, down: bool) -> void:
	if Input.is_physical_key_pressed(key) == down:
		return
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
