extends SceneTree
## Native real-time A/B: the world is static at a parked cart. Count actual
## rendered frames and Linux process CPU ticks; prove input and shutter
## correctness while waking from the idle lease.
const RECON := "res://campaign/hist_01_recon.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
const TITLE := "res://Title.tscn"
const Route := preload("res://campaign/hist_01_frontages.gd")
const SAMPLE_MSEC := 1200
var _prior_sleep := 0

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name().to_lower() != "x11" or "--fixed-fps" in OS.get_cmdline_args():
		_fail("Real-time X11 Compatibility renderer required")
		return
	if OS.low_processor_usage_mode:
		_fail("Test requires default power mode")
		return
	_prior_sleep = OS.low_processor_usage_mode_sleep_usec
	var baseline: Array[Dictionary] = []
	var candidate: Array[Dictionary] = []
	var png: PackedByteArray
	var pose: Dictionary
	var frame: PackedByteArray
	var preview_frame: PackedByteArray
	var pair_frame: PackedByteArray
	var scout_frame: PackedByteArray
	var scout_selected_frame: PackedByteArray
	var summary_frame: PackedByteArray
	var second_png: PackedByteArray
	var second_pose: Dictionary
	for enabled in [false, true, true, false]:
		var result := await _trial(enabled)
		if result.is_empty():
			_fail("Idle/input/photo/lifecycle witness failed")
			return
		if png.is_empty():
			png = result.png
			pose = result.pose
			frame = result.frame
			preview_frame = result.single.frame
			pair_frame = result.pair.frame
			scout_frame = result.scout.frame
			scout_selected_frame = result.scout_selected
			summary_frame = result.summary.frame
			second_png = result.second_png
			second_pose = result.second_pose
		elif png != result.png or pose != result.pose or frame != result.frame \
				or preview_frame != result.single.frame or pair_frame != result.pair.frame \
				or scout_frame != result.scout.frame or scout_selected_frame != result.scout_selected \
				or summary_frame != result.summary.frame \
				or second_png != result.second_png or second_pose != result.second_pose:
			_fail("Idle lease changed the visible parked frame or raw optical evidence")
			return
		print("RECON_WORLD_IDLE_PAIR ", enabled, " draws=", result.draws, " cpu_ticks=", result.cpu,
			" elapsed_ms=", result.elapsed, " first_shutter_ms=", result.shutter_ms)
		for mode in ["single", "pair"]:
			var row: Dictionary = result[mode]
			print("RECON_LIVE_PHOTO_IDLE_PAIR ", mode, " ", enabled, " draws=", row.draws,
				" cpu_ticks=", row.cpu, " elapsed_ms=", row.elapsed)
		print("RECON_SCOUT_IDLE_PAIR ", enabled, " draws=", result.scout.draws,
			" cpu_ticks=", result.scout.cpu, " elapsed_ms=", result.scout.elapsed)
		print("RECON_ROLL_IDLE_PAIR ", enabled, " draws=", result.summary.draws,
			" cpu_ticks=", result.summary.cpu, " elapsed_ms=", result.summary.elapsed)
		if enabled:
			candidate.append(result)
		else:
			baseline.append(result)
	# Same process, order reversed for the second pair. Require actual
	# skipped rendering and substantial measured process CPU reduction,
	# not just a true low-processor flag.
	for i in 2:
		var a: Dictionary = baseline[i]
		var b: Dictionary = candidate[i]
		if a.summary.draws < 8 or a.summary.cpu < 5 or b.summary.draws > maxf(2, a.summary.draws * 0.25) \
				or b.summary.cpu >= a.summary.cpu * 0.80:
			_fail("Roll summary render/CPU reduction was not established in both pairs")
			return
		if a.scout.draws < 8 or a.scout.cpu < 5 or b.scout.draws > maxf(2, a.scout.draws * 0.25) \
				or b.scout.cpu >= a.scout.cpu * 0.80:
			_fail("Scout map render/CPU reduction was not established in both pairs")
			return
		if a.draws < 8 or a.cpu < 5 or b.draws > maxf(2, a.draws * 0.25) \
				or b.cpu >= a.cpu * 0.80:
			_fail("Idle render/CPU reduction was not established in both pairs")
			return
		for mode in ["single", "pair"]:
			var original: Dictionary = a[mode]
			var reduced: Dictionary = b[mode]
			if original.draws < 8 or original.cpu < 5 or reduced.draws > maxf(2, original.draws * 0.25) \
					or reduced.cpu >= original.cpu * 0.80:
				_fail("Live photo reduction was not established in both pairs: " + mode)
				return
	# An inherited global low-power setting belongs to its caller.
	OS.low_processor_usage_mode_sleep_usec = 7119
	OS.low_processor_usage_mode = true
	change_scene_to_file(RECON)
	await scene_changed
	var inherited := current_scene
	await _wait_ms(500)
	if inherited._world_idle_lease._owns or not OS.low_processor_usage_mode \
			or OS.low_processor_usage_mode_sleep_usec != 7119:
		_fail("Changed an inherited global low-power setting")
		return
	change_scene_to_file(TITLE)
	await scene_changed
	if not OS.low_processor_usage_mode or OS.low_processor_usage_mode_sleep_usec != 7119:
		_fail("Exit altered an inherited global low-power setting")
		return
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = _prior_sleep
	print("GSA_OTA_RECON_WORLD_IDLE_NATIVE_PASS 4")
	print("GSA_OTA_RECON_PHOTO_IDLE_NATIVE_PASS 8")
	print("GSA_OTA_RECON_SCOUT_IDLE_NATIVE_PASS 4")
	print("GSA_OTA_RECON_ROLL_IDLE_NATIVE_PASS 4")
	quit.call_deferred()


func _trial(enabled: bool) -> Dictionary:
	if change_scene_to_file(TITLE) != OK:
		return _reject("title transition")
	await scene_changed
	for i in 3:
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_scene(BRIEFING):
		return _reject("briefing navigation")
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_scene(RECON):
		return _reject("Recon navigation")
	var scene := current_scene
	if not scene._world_idle_enabled:
		return _reject("native lease eligibility")
	scene._world_idle_enabled = enabled
	scene._photo_idle_enabled = enabled
	scene._scout_idle_enabled = enabled
	scene._roll_idle_enabled = enabled
	# Follow the normal keyboard route to the first frontage. Use the
	# exact physics step and release before measuring the parked view.
	var cart: Node3D = scene.get_node("Cart")
	var first := Route.local_position(Route.FRONTAGES[0])
	_key(KEY_D, true)
	for i in 210:
		if absf(cart.position.x - first.x) < 0.25:
			break
		await physics_frame
	_key(KEY_D, false)
	await physics_frame
	if absf(cart.position.x - first.x) >= 0.25:
		return _reject("first frontage approach")
	await _wait_ms(600)
	if OS.low_processor_usage_mode != enabled or scene._world_idle_lease._owns != enabled:
		return _reject("parked power lease")
	var before := _cpu_ticks()
	var draws := Engine.get_frames_drawn()
	var start := Time.get_ticks_msec()
	await _wait_ms(SAMPLE_MSEC)
	var elapsed := Time.get_ticks_msec() - start
	var ticks := _cpu_ticks() - before
	var drawn := Engine.get_frames_drawn() - draws
	if before < 0 or ticks < 0 or elapsed < SAMPLE_MSEC:
		return _reject("process CPU / elapsed sampling")
	# Perform a direct readback only after the measured interval; it
	# cannot turn the sampling interval into repeated forced redraws.
	RenderingServer.force_draw(true, 0.0)
	var visible_frame := root.get_texture().get_image()
	if visible_frame == null or visible_frame.is_empty():
		return _reject("parked framebuffer")
	var visible_bytes := visible_frame.get_data()
	var preview: Control = scene.get_node("HUD/PhotoPreview")
	var parked := cart.position
	var shutter_start := Time.get_ticks_msec()
	await _tap(KEY_C)
	if not await _wait_preview(preview):
		return _reject("first shutter preview")
	var shutter_ms := Time.get_ticks_msec() - shutter_start
	if OS.low_processor_usage_mode or scene._world_idle_lease._owns:
		return _reject("shutter wake")
	var observation: Dictionary = scene.camera_observation()
	if observation.is_empty() or observation.png.is_empty() or observation.metadata.intended_frontage != Route.FRONTAGES[0][0]:
		return _reject("raw observation identity")
	# A modal photo must still block cart motion.
	_key(KEY_D, true)
	for i in 4:
		await physics_frame
	_key(KEY_D, false)
	if cart.position != parked:
		return _reject("modal drive lock")
	var single := await _measure_live_photo(scene, enabled)
	if single.is_empty():
		return _reject("single-photo stationary measurement")
	await _tap(KEY_ESCAPE)
	if preview.visible or OS.low_processor_usage_mode:
		return _reject("preview close")
	await _tap(KEY_Q)
	await _tap(KEY_C)
	if not await _wait_preview(preview):
		return _reject("second shutter")
	var second: Dictionary = scene.camera_observation()
	if second.is_empty() or second.png == observation.png or second.metadata.pose == observation.metadata.pose:
		return _reject("different heading retake")
	if scene.camera_observation_at(0) != observation:
		return _reject("original raw evidence changed")
	await _wait_ms(500)
	if OS.low_processor_usage_mode != enabled:
		return _reject("retake idle")
	await _tap(KEY_P)
	if OS.low_processor_usage_mode or scene._pair_reference != 1:
		return _reject("pin wake")
	await _tap(KEY_LEFT)
	if OS.low_processor_usage_mode or scene._viewing != 0:
		return _reject("selection wake")
	await _tap(KEY_P)
	var pair_panel: Control = scene.get_node("HUD/PhotoPair")
	if OS.low_processor_usage_mode or not pair_panel.visible:
		return _reject("pair open")
	var pair := await _measure_live_photo(scene, enabled)
	if pair.is_empty():
		return _reject("paired-photo stationary measurement")
	await _tap(KEY_ESCAPE)
	if pair_panel.visible or not preview.visible or OS.low_processor_usage_mode:
		return _reject("pair close")
	await _tap(KEY_ESCAPE)
	if preview.visible:
		return _reject("second preview close")
	await _wait_ms(500)
	if OS.low_processor_usage_mode != enabled:
		return _reject("idle after preview")
	# The filled provisional report stays unchanged while the modal
	# blocks driving and shutter input. F and Esc must wake before closing.
	await _tap(KEY_F)
	var summary_panel: Control = scene.get_node("HUD/RollSummary")
	if not summary_panel.visible or OS.low_processor_usage_mode:
		return _reject("roll summary open")
	var saved_summary: Dictionary = scene.current_roll_framing()
	var summary := await _measure_live_photo(scene, enabled)
	if summary.is_empty():
		return _reject("roll summary stationary measurement")
	await _tap(KEY_C)
	if OS.low_processor_usage_mode or not summary_panel.visible or scene._roll.capture_count()!=2:
		return _reject("roll summary shutter lock")
	_key(KEY_S, true)
	await physics_frame
	await _tap(KEY_F)
	if summary_panel.visible or OS.low_processor_usage_mode or root.disable_3d:
		return _reject("roll summary close")
	await physics_frame
	_key(KEY_S, false)
	await physics_frame
	if cart.position != parked or scene.current_roll_framing() != saved_summary \
			or scene.camera_observation_at(0) != observation or scene.camera_observation_at(1) != second:
		return _reject("roll summary evidence and held-key lock")
	await _tap(KEY_F)
	await _wait_ms(500)
	if not summary_panel.visible or OS.low_processor_usage_mode != enabled:
		return _reject("roll summary reacquire")
	await _tap(KEY_ESCAPE)
	if summary_panel.visible or OS.low_processor_usage_mode:
		return _reject("roll summary escape")
	await _wait_ms(500)
	if OS.low_processor_usage_mode != enabled:
		return _reject("world idle after roll summary")
	# The map opens with a clean draw, then may quiesce. A key changes
	# the cursor/pin immediately, with no mutation of survey evidence.
	await _tap(KEY_M)
	if not scene._scout_map.visible or OS.low_processor_usage_mode:
		return _reject("scout map wake")
	var scout := await _measure_live_photo(scene, enabled)
	if scout.is_empty():
		return _reject("scout stationary measurement")
	var cursor: int = scene._scout_map._cursor
	await _tap(KEY_RIGHT)
	if OS.low_processor_usage_mode or scene._scout_map._cursor != cursor + 1:
		return _reject("scout cursor wake")
	await _tap(KEY_ENTER)
	if OS.low_processor_usage_mode or scene._scout_map._pin != cursor + 1:
		return _reject("scout pin wake")
	var selection := await _measure_live_photo(scene, enabled)
	if selection.is_empty() or selection.frame == scout.frame:
		return _reject("scout selection display and reacquisition")
	await _tap(KEY_DELETE)
	if OS.low_processor_usage_mode or scene._scout_map._pin != -1:
		return _reject("scout clear wake")
	await _tap(KEY_LEFT)
	if scene._scout_map._cursor != cursor:
		return _reject("scout cursor restore")
	await _wait_ms(500)
	if OS.low_processor_usage_mode != enabled or cart.position != parked \
			or scene.camera_observation_at(0) != observation or scene.camera_observation_at(1) != second:
		return _reject("scout custody, cart and lease")
	await _tap(KEY_M)
	if scene._scout_map.visible or OS.low_processor_usage_mode or root.disable_3d:
		return _reject("scout map close")
	await _wait_ms(500)
	if OS.low_processor_usage_mode != enabled:
		return _reject("idle after map")
	_key(KEY_D, true)
	for i in 8:
		await physics_frame
	_key(KEY_D, false)
	if cart.position.x <= parked.x + 0.2 or OS.low_processor_usage_mode:
		return _reject("drive wake / displacement")
	await _wait_ms(500)
	if OS.low_processor_usage_mode != enabled:
		return _reject("idle after driving")
	await _tap(KEY_ESCAPE)
	if not await _wait_scene(BRIEFING) or OS.low_processor_usage_mode \
			or OS.low_processor_usage_mode_sleep_usec != _prior_sleep:
		return _reject("scene-exit power restore")
	return {"draws": drawn, "cpu": ticks, "elapsed": elapsed,
		"shutter_ms": shutter_ms, "png": observation.png, "pose": observation.metadata.pose, "frame": visible_bytes,
		"single": single, "pair": pair, "second_png": second.png, "second_pose": second.metadata.pose,
		"scout": scout, "scout_selected": selection.frame, "summary": summary}


func _measure_live_photo(scene: Node, enabled: bool) -> Dictionary:
	await _wait_ms(500)
	if OS.low_processor_usage_mode != enabled or scene._world_idle_lease._owns != enabled \
			or not root.disable_3d:
		return {}
	var before := _cpu_ticks()
	var draws := Engine.get_frames_drawn()
	var start := Time.get_ticks_msec()
	await _wait_ms(SAMPLE_MSEC)
	var ticks := _cpu_ticks() - before
	var drawn := Engine.get_frames_drawn() - draws
	var elapsed := Time.get_ticks_msec() - start
	if before < 0 or ticks < 0 or elapsed < SAMPLE_MSEC:
		return {}
	RenderingServer.force_draw(true, 0.0)
	var frame := root.get_texture().get_image()
	if frame == null or frame.is_empty():
		return {}
	return {"draws": drawn, "cpu": ticks, "elapsed": elapsed, "frame": frame.get_data()}


func _reject(stage: String) -> Dictionary:
	printerr("Recon idle trial failed at ", stage, "; low_power=", OS.low_processor_usage_mode,
		", sleep=", OS.low_processor_usage_mode_sleep_usec)
	return {}


func _cpu_ticks() -> int:
	var file := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if file == null:
		return -1
	var value := file.get_line()
	var fields := value.substr(value.rfind(")") + 2).split(" ", false)
	# Following the process name, field 3 is at slot zero; 14/15 are
	# user/system CPU times for this process, including renderer threads.
	return int(fields[11]) + int(fields[12]) if fields.size() > 12 else -1


func _wait_ms(ms: int) -> void:
	var until := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		await process_frame


func _wait_scene(path: String) -> bool:
	var until := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < until:
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _wait_preview(preview: Control) -> bool:
	var until := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < until:
		if preview.visible:
			return true
		await process_frame
	return false


func _tap(code: Key) -> void:
	_key(code, true)
	await process_frame
	_key(code, false)
	await process_frame


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _fail(message: String) -> void:
	printerr("Recon world idle: " + message)
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = _prior_sleep
	quit(1)
