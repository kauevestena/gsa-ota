extends SceneTree
## Follow the public keyboard path. Private XDG roots only for native evidence.
const TITLE := "res://Title.tscn"
const BRIEF := "res://campaign/story_briefing.tscn"
const RECON := "res://campaign/hist_01_recon.tscn"
const ROUTE := preload("res://campaign/hist_01_frontages.gd")
const MAP := preload("res://campaign/hist_01_scout_map.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var box := Rect2(0, 0, 10, 10)
	var card := Rect2(0, 0, 80, 40)
	var p := MAP.world_to_card(Vector2.ZERO, box, card)
	assert(MAP.world_to_card(Vector2(1, 1), box, card) - p == Vector2(4, 4))
	assert(change_scene_to_file(TITLE) == OK and await _wait_for(TITLE))
	for i in 3:
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	assert(await _wait_for(BRIEF))
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	assert(await _wait_for(RECON))
	var cart: Node3D = current_scene.get_node("Cart")
	var map: Control = current_scene.get_node("HUD/ScoutMap")
	var pin: Label = current_scene.get_node("HUD/ScoutPin")
	var revisit: Control = current_scene.get_node("HUD/Revisit")
	var register: Label = current_scene.get_node("HUD/Register")
	var preview: Control = current_scene.get_node("HUD/PhotoPreview")
	var count: Label = current_scene.get_node("HUD/CaptureCount")
	var before_files := DirAccess.get_files_at("user://")
	var before_dirs := DirAccess.get_directories_at("user://")
	_key(KEY_D, true)
	for i in 150:
		if absf(cart.position.x - ROUTE.local_position(ROUTE.FRONTAGES[0]).x) < 0.2:
			break
		await physics_frame
	_key(KEY_D, false)
	await physics_frame
	assert(absf(cart.position.x - ROUTE.local_position(ROUTE.FRONTAGES[0]).x) < 0.25)
	var native := DisplayServer.get_name() != "headless"
	var before: Dictionary = {}
	if native:
		await _tap(KEY_C)
		for i in 20:
			if preview.visible:
				break
			await process_frame
		before = current_scene.camera_observation()
		assert(preview.visible and before.png.size() > 200)
		await _tap(KEY_ESCAPE)
		assert(not preview.visible)
	await _tap(KEY_E)
	await _tap(KEY_M)
	assert(map.visible and map.has_focus() and not pin.visible)
	assert(map.get("_sites").size() == 20 and map.get("_heading").x > 0.1 and map.get("_heading").y < -0.8)
	for i in 20:
		assert(map.get("_sites")[i] == ROUTE.local_position(ROUTE.FRONTAGES[i]))
		assert(map.get("_sites")[i].z < map.get("_lane").position.y)
	var stopped := cart.position
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	assert(map.get("_pin") == 1)
	for key: Key in [KEY_SPACE, KEY_C, KEY_U, KEY_O, KEY_B, KEY_TAB]:
		await _tap(key)
	assert(map.visible and map.has_focus() and not preview.visible and not revisit.visible)
	assert(cart.position == stopped and register.text == "Recon visits: 0 / 20")
	assert(count.text == ("Raw photos: 1" if native else "Raw photos: 0"))
	assert(DirAccess.get_files_at("user://") == before_files and DirAccess.get_directories_at("user://") == before_dirs)
	if native:
		await RenderingServer.frame_post_draw
		var screenshot := root.get_texture().get_image()
		assert(screenshot.save_png("user://scout-map-witness.png") == OK)
		print("GSA_OTA_HIST01_SCOUT_MAP_FRAME ", screenshot.get_size())
	_key(KEY_RIGHT, true)
	await process_frame
	await _tap(KEY_ESCAPE)
	assert(not map.visible and pin.visible and pin.text.contains(str(ROUTE.FRONTAGES[1][0])))
	for i in 4:
		await physics_frame
	assert(cart.position == stopped)
	_key(KEY_RIGHT, false)
	await _tap(KEY_M)
	assert(map.visible and map.get("_cursor") == 1)
	await _tap(KEY_DELETE)
	await _tap(KEY_M)
	assert(not map.visible and not pin.visible)
	await _tap(KEY_Q)
	if native:
		await _tap(KEY_C)
		for i in 20:
			if preview.visible:
				break
			await process_frame
		var after: Dictionary = current_scene.camera_observation()
		assert(preview.visible and after.png == before.png)
		assert(after.metadata.pose == before.metadata.pose and after.metadata.intrinsics_px == before.metadata.intrinsics_px)
		assert(after.metadata.capture_id != before.metadata.capture_id)
		await _tap(KEY_ESCAPE)
	_key(KEY_D, true)
	for i in 5:
		await physics_frame
	_key(KEY_D, false)
	assert(cart.position.x > stopped.x and register.text == "Recon visits: 0 / 20")
	await _tap(KEY_ESCAPE)
	assert(await _wait_for(BRIEF))
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	assert(await _wait_for(RECON) and not current_scene.get_node("HUD/ScoutPin").visible)
	print("GSA_OTA_HIST01_SCOUT_MAP_PASS native=", native)
	quit()


func _wait_for(path: String) -> bool:
	for i in 30:
		if current_scene != null and current_scene.scene_file_path == path:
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
