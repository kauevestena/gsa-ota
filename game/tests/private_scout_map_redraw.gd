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

	var map: Control = current_scene.get_node("HUD/ScoutMap")
	await _tap(KEY_M)
	assert(map.visible and map.has_focus() and root.disable_3d)
	assert(map._cursor == 0 and map._pin == -1)
	var before_dirs := DirAccess.get_directories_at("user://")
	var before_files := DirAccess.get_files_at("user://")
	var truth: Array = []
	for mode: bool in [false,true,true,false,false,true,true,false]:
		map._private_skip_inert_keys = mode
		var started: int = map._private_draw_count
		var cpu: int = map._private_draw_usec
		var wall := Time.get_ticks_usec()
		for repeat in 5:
			for k: Key in [KEY_LEFT,KEY_DELETE,KEY_C,KEY_U,KEY_O,KEY_SPACE,KEY_TAB]:
				await _tap(k)
			assert(map._cursor == 0 and map._pin == -1)
		wall = Time.get_ticks_usec() - wall
		var delta_draw: int = map._private_draw_count - started
		var delta_cpu: int = map._private_draw_usec - cpu
		if (mode and delta_draw != 0) or (not mode and delta_draw != 35):
			push_error("Wrong number of intentional idle redraws: " + str(delta_draw))
			quit(1)
			return
		var recorded: Array = []
		for k: Key in [KEY_RIGHT,KEY_RIGHT,KEY_ENTER,KEY_LEFT,KEY_DELETE,KEY_LEFT]:
			await _tap(k)
			await RenderingServer.frame_post_draw
			var bitmap := root.get_texture().get_image()
			assert(bitmap.get_size() == Vector2i(960,540))
			recorded.append([map._cursor,map._pin,bitmap.get_data()])
		if truth.is_empty():
			truth = recorded
		elif truth != recorded:
			push_error("Changed visible map pixels or selected pin")
			quit(1)
			return
		print("GSA_PRIVATE_SCOUT_MAP_REDRAW_COST ", JSON.stringify([mode,delta_draw,delta_cpu,wall]))
	assert(map._cursor == 0 and map._pin == -1 and root.disable_3d)
	await _tap(KEY_ESCAPE)
	assert(not map.visible and not root.disable_3d)
	assert(before_dirs == DirAccess.get_directories_at("user://") and before_files == DirAccess.get_files_at("user://"))
	print("GSA_PRIVATE_SCOUT_MAP_EXACT_PASS 6")
	quit()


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


func _wait_for(path: String) -> bool:
	for i in 30:
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false
