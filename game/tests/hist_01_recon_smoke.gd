extends SceneTree
## Enter through the normal title and briefing. Drive all twenty frontages
## using keys; the test reads cart position but never moves it directly.

const TITLE := "res://Title.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
const RECON := "res://campaign/hist_01_recon.tscn"
const ROUTE := preload("res://campaign/hist_01_frontages.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		_fail("No normal title")
		return
	var before := DirAccess.get_files_at("user://")
	for i in range(3):
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		_fail("Could not open story briefing")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		_fail("The briefing must expose the recon route by keyboard")
		return
	var cart: Node3D = current_scene.get_node("Cart")
	var register: Label = current_scene.get_node("HUD/Register")
	var message: Label = current_scene.get_node("HUD/Status")
	# The static roll idle predicate must depend on the exact opaque
	# canvas, even when explicitly probed in this fixed-step test.
	await _tap(KEY_F)
	var panel: ColorRect = current_scene.get_node("HUD/RollSummary")
	var old_idle: bool = current_scene._roll_idle_enabled
	current_scene._roll_idle_enabled = true
	if not panel.visible or not current_scene._static_roll_summary():
		_fail("Full roll overlay did not own its idle scope")
		return
	var full_size := panel.size
	panel.size.x -= 32.0
	if root.disable_3d or current_scene._static_roll_summary():
		_fail("Reduced roll overlay retained its idle scope")
		return
	panel.size = full_size
	if not root.disable_3d or not current_scene._static_roll_summary():
		_fail("Full roll overlay did not restore its scope")
		return
	current_scene._roll_idle_enabled = old_idle
	await _tap(KEY_F)
	if panel.visible or root.disable_3d:
		_fail("Roll overlay did not release its scope")
		return
	await _tap(KEY_SPACE)
	if register.text != "Recon visits: 0 / 20" or not message.text.begins_with("Move alongside"):
		_fail("An inspection outside the frontage window counted")
		return
	_key(KEY_D, true)
	await _tap(KEY_SPACE)
	if not message.text.begins_with("Stop the cart"):
		_fail("Inspection was not rejected while moving")
		return
	_key(KEY_D, false)
	var seen := {}
	for i in ROUTE.FRONTAGES.size():
		var frontage: Array = ROUTE.FRONTAGES[i]
		var site := ROUTE.local_position(frontage)
		if frontage[0] in seen or absf(site.x - (20.0 + 10.0 * i)) > 0.001 \
				or site.y != 1.0 or site.z != -5.0:
			_fail("Authored frontage was lost, moved or duplicated")
			return
		seen[frontage[0]] = true
		var advance := KEY_D if i < 1 else KEY_RIGHT
		_key(advance, true)
		for tick in range(200):
			if absf(site.x - cart.position.x) < 0.25:
				break
			await physics_frame
		_key(advance, false)
		await physics_frame
		if absf(site.x - cart.position.x) > 0.35:
			_fail("Cart did not reach frontage %d" % (i + 1))
			return
		await _tap(KEY_SPACE)
		if register.text != ("Recon visits: %d / 20" % (i + 1)):
			_fail("The right inspection did not increment exactly once")
			return
		if i == ROUTE.FRONTAGES.size() - 1 and not message.text.contains("no survey product was delivered"):
			_fail("Recon incorrectly claims completion of the survey")
			return
		await _tap(KEY_SPACE)
		if not message.text.contains("already inspected") or register.text != ("Recon visits: %d / 20" % (i + 1)):
			_fail("Repeated inspection double-counted")
			return
	_key(KEY_A, true)
	var last_x := cart.position.x
	for tick in range(12):
		await physics_frame
	_key(KEY_A, false)
	if cart.position.x >= last_x or seen.size() != 20:
		_fail("The cart could not return west, or the route lost targets")
		return
	await _tap(KEY_ESCAPE)
	if not await _wait_for(BRIEFING) or DirAccess.get_files_at("user://") != before:
		_fail("Recon did not return to briefing, or wrote a save")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON) or current_scene.get_node("HUD/Register").text != "Recon visits: 0 / 20":
		_fail("Re-entered recon should start a fresh visit count")
		return
	print("GSA_OTA_HIST01_RECON_PASS 20")
	quit()


func _wait_for(path: String) -> bool:
	for tick in range(15):
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _tap(key: Key) -> void:
	_key(key, true)
	await process_frame
	_key(key, false)
	await process_frame


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = 0 if code == KEY_RIGHT else code
	event.pressed = down
	Input.parse_input_event(event)


func _fail(message: String) -> void:
	printerr("HIST-01 recon: " + message)
	quit(1)
