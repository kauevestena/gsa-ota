extends SceneTree

const Card = preload("res://street/survey_status_card.gd")
const VIEW := Vector2i(960, 540)

func _initialize() -> void:
	_run.call_deferred()

func _tap(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		Input.parse_input_event(key)
		Input.flush_buffered_events()

func _workers() -> int:
	var total := 0
	for node: Node in root.get_children():
		total += int(node is Card.CoverageGlyphPreparation)
	return total

func _short_approach() -> bool:
	_tap(KEY_E)
	for tick in 4:
		await physics_frame
		if _workers() != 0 or Card._prepared_font:
			return false
	return current_scene.is_entering_survey_car()

func _blocked_approach() -> bool:
	var street := current_scene
	var car := street.get_node("SurveyCar") as Node3D
	var walker := street.get_node("Walker") as Node3D
	var side := 1.0 if car.to_local(walker.global_position).x >= 0.0 else -1.0
	var wall := StaticBody3D.new()
	var blocker := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 2.15, 2.3)
	blocker.shape = box
	wall.add_child(blocker)
	street.add_child(wall)
	wall.global_position = car.to_global(Vector3(side * 1.22, 0.28, 0.45))
	for tick in 3:
		await physics_frame
	_tap(KEY_E)
	for tick in 16:
		await physics_frame
	var blocked: bool = not street.is_entering_survey_car() and not car.occupied 		and _workers() == 0 and not Card._prepared_font
	wall.queue_free()
	for tick in 3:
		await physics_frame
	return blocked

func _run() -> void:
	var locale := "pt_BR" if "--pt" in OS.get_cmdline_user_args() else "en_US"
	var late_cancel := "--late-cancel" in OS.get_cmdline_user_args()
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	TranslationServer.set_locale(locale)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Street was not reachable by its ordinary keyboard entry")
	_tap(KEY_ENTER)
	await scene_changed
	if not await _blocked_approach():
		return _fail("A blocked door started coverage preparation or boarding")
	if not await _short_approach():
		return _fail("Accepted E did not start boarding without warming a font immediately")
	if late_cancel:
		for tick in 15:
			await physics_frame
		if OS.get_processor_count() >= 4 and not Card._prepared_font:
			return _fail("The late cancellation must coincide with a scheduled worker")
	_tap(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != "res://Title.tscn":
		return _fail("Esc could not cancel the ordinary street attempt")
	if late_cancel:
		for tick in 150:
			if _workers() == 0:
				break
			OS.delay_msec(1)
			await process_frame
		if _workers() != 0:
			return _fail("An already started worker survived leaving the street")
	else:
		for tick in 20:
			await physics_frame
		if _workers() != 0 or Card._prepared_font or not Card.CoverageLine._resume_seed.is_empty():
			return _fail("The discarded Street attempt started a font worker")
	_tap(KEY_ENTER)
	await scene_changed
	if late_cancel:
		_tap(KEY_E)
	elif not await _short_approach():
		return _fail("Ordinary re-entry did not start a clean new attempt")
	var car := current_scene.get_node("SurveyCar")
	var seated := false
	for tick in 240:
		await physics_frame
		if car.occupied:
			seated = true
			break
	if not seated:
		return _fail("The normal animated boarding did not seat the player")
	# Submit the earliest valid F, without waiting for a font worker.
	_tap(KEY_F)
	for tick in 6:
		await process_frame
	var survey = current_scene.get_node("StreetSurvey")
	if survey._job == null or not survey._route_map.visible or "0/12 m²" not in survey._hud.text:
		return _fail("Earliest F did not start the normal survey and map")
	if not late_cancel and locale == "en_US" and OS.get_processor_count() >= 4 and not survey._hud._coverage._from_prepared:
		return _fail("Usual English entry did not use the finished background shape")
	if locale == "pt_BR" and (survey._hud._coverage._from_prepared or Card.CoverageLine._resume_filled_face.is_valid()):
		return _fail("Portuguese erroneously used the English prepared prompt")
	if files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
		return _fail("The unchanged opening prompt created a save")
	if DisplayServer.get_name() != "headless" and not await _finish_vehicle_mix():
		return _fail("Could not retire original vehicle audio cleanly")
	unload_current_scene()
	for tick in 4:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	print("GSA_OTA_BOARDING_COVERAGE_LATE_CANCEL_PASS " if late_cancel else "GSA_OTA_BOARDING_COVERAGE_DELAY_PASS ", locale)
	quit()

func _finish_vehicle_mix() -> bool:
	var vehicle_audio := current_scene.get_node("VehicleAudio")
	vehicle_audio.set_process(false)
	var players: Array[AudioStreamPlayer] = []
	for child: Node in vehicle_audio.get_children():
		if child is AudioStreamPlayer:
			players.append(child)
	if players.size() != 3:
		return false
	var started := 0
	for player in players:
		started += int(player.playing)
		player.stop()
	if started != 3:
		return false
	var grace_ms := maxi(80, ceili(AudioServer.get_output_latency() * 3000.0))
	var until := Time.get_ticks_msec() + grace_ms
	while Time.get_ticks_msec() < until:
		OS.delay_msec(4)
		await process_frame
	for player in players:
		if player.playing:
			return false
	return true


func _fail(msg: String) -> void:
	push_error(msg)
	quit(1)
