extends "res://tests/drive_survey_smoke.gd"

const Card = preload("res://street/survey_status_card.gd")
const VIEW := Vector2i(960, 540)
var _preflight := "--preflight-only" in OS.get_cmdline_user_args()


func _run() -> void:
	if DisplayServer.get_name() == "headless" and not _preflight:
		return _fail("The first-visible-prompt comparison needs a renderer")
	var data_root := OS.get_environment("GSA_OTA_TEST_DATA")
	if data_root.is_empty() or data_root != OS.get_environment("XDG_DATA_HOME") \
			or not FileAccess.file_exists(data_root.path_join(".ota-depot-test-marker")):
		return _fail("The first prompt must be tested with an isolated new save slot")
	TranslationServer.set_locale("en_US")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Street must be reachable by normal title keyboard focus")
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	await _tap(KEY_E)
	var car := current_scene.get_node("SurveyCar") as SurveyCar
	if car == null or not await BoardingWait.until_seated(self, car):
		return _fail("Could not board through Street's ordinary route")
	var survey = current_scene.get_node("StreetSurvey")
	var hud: Card = survey._hud
	var map: Control = survey._route_map
	for i in 120:
		if Card.CoverageLine._resume_seed_row == Card.CoverageGlyphPreparation.EMPTY_ROW:
			break
		await process_frame
	if not "F  Accept" in hud.text or map.visible \
			or Card.CoverageLine._resume_seed_row != Card.CoverageGlyphPreparation.EMPTY_ROW:
		return _fail("Expected the prepared row before the first survey prompt")
	var seed: Dictionary = Card.CoverageLine._resume_seed.duplicate(true)
	var sample := _appearance(hud, map)
	_key(KEY_F, true)
	_key(KEY_F, false)
	for i in 12:
		if _preflight:
			await process_frame
		else:
			await RenderingServer.frame_post_draw
		if map.visible and hud.visible and "0/12 m²" in hud.text:
			break
	if not map.visible or not hud.visible or not "0/12 m²" in hud.text or "F  Accept" in hud.text \
			or not DirAccess.get_files_at("user://").is_empty():
		return _fail("The ordinary first F did not show the initial survey without writing a save")
	var seeded := _appearance(hud, map)
	if sample[0] == seeded[0] or seed.size() != 4:
		return _fail("The first F did not consume the complete prepared row")
	var camera := root.get_camera_3d()
	var car_pose := car.global_transform
	var camera_pose := camera.global_transform
	paused = true
	var first := PackedByteArray()
	if not _preflight:
		first = _pixels()
	Card.CoverageLine._invalidate_seed()
	hud._coverage.reset()
	hud._layout_status()
	var foreground := _appearance(hud, map)
	var direct := PackedByteArray()
	if not _preflight:
		await process_frame
		await RenderingServer.frame_post_draw
		direct = _pixels()
	var font := hud._lines[1].get_theme_font("font")
	Card.CoverageLine._invalidate_seed()
	hud._coverage.reset()
	hud._coverage.accept_prepared(Card.CoverageGlyphPreparation.EMPTY_ROW, font, seed)
	hud._layout_status()
	var repeat := _appearance(hud, map)
	var again := PackedByteArray()
	if not _preflight:
		await process_frame
		await RenderingServer.frame_post_draw
		again = _pixels()
	paused = false
	if seeded != foreground or foreground != repeat or camera != root.get_camera_3d() \
			or not car.global_transform.is_equal_approx(car_pose) \
			or not camera.global_transform.is_equal_approx(camera_pose):
		return _fail("Prepared versus foreground shaping changed the prompt, route map, or camera")
	if not _preflight and (first.is_empty() or first != direct or direct != again):
		return _fail("The first visible prompt is not pixel-identical to foreground shaping")
	# Retire the occupied car's three audio loops only after all
	# gameplay and image comparisons; the fixed-FPS test can otherwise
	# unload the scene before the real-time audio device mixes its stop.
	if not _preflight and not await _finish_vehicle_mix():
		return _fail("The acquired Street scene could not drain vehicle audio")
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _preflight:
		await RenderingServer.frame_post_draw
	print("GSA_OTA_HUD_FIRST_PROMPT_PREFLIGHT_PASS 2" if _preflight else "GSA_OTA_HUD_FIRST_PROMPT_NATIVE_PASS 2")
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
	print("GSA_OTA_HUD_FIRST_PROMPT_MIX_RETIRED_PASS 3")
	return true


func _appearance(hud: Card, map: Control) -> Array:
	return [hud.text, hud._coverage._active.duplicate(true), hud._coverage._measured,
		hud._coverage._ascent, hud.get_global_rect(), map.get_global_rect(), map.visible]


func _pixels() -> PackedByteArray:
	var frame := root.get_texture().get_image()
	return frame.get_data() if frame != null and frame.get_size() == VIEW else PackedByteArray()
