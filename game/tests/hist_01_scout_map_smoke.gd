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
	var controls: Label = current_scene.get_node("HUD/Controls")
	var waypoint: Label = current_scene.get_node("HUD/Waypoint")
	assert(waypoint.text.contains("frontage 01") and waypoint.text.contains("in inspection range"))
	var legend_width := controls.get_theme_font("font").get_string_size(controls.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, controls.get_theme_font_size("font_size")).x
	assert(controls.position.x + legend_width + 16.0 <= waypoint.position.x)
	print("GSA_OTA_HIST01_SCOUT_LEGEND_GAP_PASS")
	var hen: MeshInstance3D = cart.get_node("GimbalinaPerch")
	var bounds := _perch_bounds(hen)
	assert(is_equal_approx(bounds.position.y, 0.4) and bounds.end.y < 0.82)
	assert(bounds.position.x > -0.46 and bounds.end.x < -0.12)
	assert(bounds.position.z > -0.18 and bounds.end.z < 0.22)
	assert(hen.layers == 2 and hen.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert(hen.mesh.get_surface_count() == 1 and hen.mesh.get_faces().size() <= 2400)
	var native := DisplayServer.get_name() != "headless"
	var before: Dictionary = {}
	var hen_frame: Image
	if native:
		var camera: Camera3D = current_scene.get_node("Camera")
		var screen := Rect2(camera.unproject_position(cart.to_global(bounds.position)), Vector2.ZERO)
		for i in 8:
			screen = screen.expand(camera.unproject_position(cart.to_global(bounds.get_endpoint(i))))
		await RenderingServer.frame_post_draw
		var shown := root.get_texture().get_image()
		hen.hide()  # Negative control in the isolated renderer, not a player action.
		await process_frame
		await RenderingServer.frame_post_draw
		var hidden := root.get_texture().get_image()
		assert(_only_inside(shown, hidden, Rect2i(screen.grow(2))))
		hen_frame = shown
		print("GSA_OTA_HIST01_SCOUT_GIMBALINA_DISPLAY_PASS")
		await _tap(KEY_C)
		for i in 20:
			if preview.visible:
				break
			await process_frame
		before = current_scene.camera_observation()
		assert(preview.visible and before.png.size() > 200)
		await _tap(KEY_ESCAPE)
		assert(not preview.visible)
		hen.show()
	await _tap(KEY_E)
	await _tap(KEY_M)
	assert(map.visible and map.has_focus() and not pin.visible)
	assert(root.disable_3d)
	# The idle predicate needs the identical full-map ownership scope,
	# even when explicitly probed in this fixed-step/headless test.
	var recon := current_scene
	var original_idle: bool = recon._scout_idle_enabled
	recon._scout_idle_enabled = true
	assert(recon._static_scout_map())
	# A reduced card is no longer opaque over the entire window.
	var saved_right := map.offset_right
	map.offset_right -= 36.0
	await process_frame
	assert(not root.disable_3d and not recon._static_scout_map())
	map.offset_right = saved_right
	await process_frame
	assert(root.disable_3d and recon._static_scout_map())
	# A competing modal must release ownership even though the map covers
	# the canvas. Restore it without leaving a test-only power flag on.
	var summary: Control = recon.get_node("HUD/RollSummary")
	summary.show()
	assert(not recon._static_scout_map() and not root.disable_3d)
	summary.hide()
	assert(root.disable_3d and recon._static_scout_map())
	recon._scout_idle_enabled = original_idle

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
		assert(hen_frame.save_png("user://scout-gimbalina-witness.png") == OK)
		print("GSA_OTA_HIST01_SCOUT_MAP_FRAME ", screenshot.get_size())
	_key(KEY_RIGHT, true)
	await process_frame
	await _tap(KEY_ESCAPE)
	assert(not map.visible and pin.visible and pin.text.contains(str(ROUTE.FRONTAGES[1][0])))
	assert(not root.disable_3d)

	for i in 4:
		await physics_frame
	assert(cart.position == stopped)
	_key(KEY_RIGHT, false)
	await _tap(KEY_M)
	assert(map.visible and map.get("_cursor") == 1)
	await _tap(KEY_DELETE)
	await _tap(KEY_M)
	assert(not map.visible and not pin.visible)
	assert(not root.disable_3d)
	# Existing outer viewport ownership survives both menu close and exit.
	root.disable_3d = true
	await _tap(KEY_M)
	assert(map.visible and root.disable_3d)
	await _tap(KEY_M)
	assert(not map.visible and root.disable_3d)
	root.disable_3d = false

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
		print("GSA_OTA_HIST01_SCOUT_GIMBALINA_RAW_UNCHANGED")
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
	await _tap(KEY_M)
	assert(root.disable_3d)
	assert(change_scene_to_file(BRIEF) == OK and await _wait_for(BRIEF))
	assert(not root.disable_3d)
	print("GSA_OTA_HIST01_SCOUT_DRAW_SCOPE_PASS")
	print("GSA_OTA_HIST01_SCOUT_MAP_PASS native=", native)
	quit()


func _perch_bounds(hen: MeshInstance3D) -> AABB:
	var points := hen.mesh.get_faces()
	var bounds := AABB(hen.transform * points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(hen.transform * point)
	return bounds


func _only_inside(shown: Image, hidden: Image, region: Rect2i) -> bool:
	shown.convert(Image.FORMAT_RGB8)
	hidden.convert(Image.FORMAT_RGB8)
	var width := shown.get_width()
	var height := shown.get_height()
	assert(hidden.get_size() == shown.get_size())
	assert(Rect2i(0, 0, width, height).encloses(region))
	var a := shown.get_data()
	var b := hidden.get_data()
	var changed := 0
	for row in height:
		var first := row * width * 3
		var last := first + width * 3
		if row < region.position.y or row >= region.end.y:
			if a.slice(first, last) != b.slice(first, last):
				return false
			continue
		var start := first + region.position.x * 3
		var end := first + region.end.x * 3
		if a.slice(first, start) != b.slice(first, start) or a.slice(end, last) != b.slice(end, last):
			return false
		for offset in range(start, end, 3):
			if a[offset] != b[offset] or a[offset + 1] != b[offset + 1] or a[offset + 2] != b[offset + 2]:
				changed += 1
	return changed >= 40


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
