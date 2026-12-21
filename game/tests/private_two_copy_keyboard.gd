extends "res://tests/hist_01_recon_smoke.gd"

const Store := preload("res://campaign/hist_01_evidence_store.gd")
const Fixture := preload("res://tests/private_two_copy_fixture.gd")


func _run() -> void:
	var roots := DirAccess.open("user://")
	if roots == null or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(Store.VAULT)):
		return _fail("Needs a fresh isolated test profile")
	var expected := []
	var paths := {}
	var snapshot := {}
	for i in 2:
		var fixture := Fixture.fixtures(i + 1)
		var write := Store.offload(fixture)
		if write.status != "protected" or write.slot != i + 1:
			return _fail("Synthetic test batches could not be protected")
		var selected := Store.load_slot(i + 1, Store.VAULT, true)
		if selected.status != "verified" or selected.records != fixture:
			return _fail("Seeded raw records did not round-trip")
		expected.append([selected.digest, selected.first_image.get_data(), selected.records])
		var path := Store.VAULT + ("/batch-%02d/raw-%s.bin" % [i + 1, selected.digest])
		paths[i] = path
		snapshot[i] = FileAccess.get_file_as_bytes(path)
	change_scene_to_file(TITLE)
	if not await _wait_for(TITLE):
		return _fail("Title did not load")
	for i in 3:
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		return _fail("Story keyboard entry failed")
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		return _fail("Scout keyboard entry failed")
	var view := current_scene.get_node("HUD/CustodyView")
	var stock := "--stock-one-copy" in OS.get_cmdline_user_args()
	view._decode_memo._private_second_enabled = not stock
	var times := []
	for n in 11:
		var direction: Key = KEY_O if n == 0 else (KEY_UP if n % 2 == 1 else KEY_DOWN)
		var id := 1 if n % 2 == 0 else 0
		var start := Time.get_ticks_usec()
		_key(direction, true)
		Input.flush_buffered_events()
		var handler := Time.get_ticks_usec() - start
		if DisplayServer.get_name() == "headless":
			await process_frame
		else:
			await RenderingServer.frame_post_draw
		var presented := Time.get_ticks_usec() - start
		_key(direction, false)
		Input.flush_buffered_events()
		if not view.visible or view._digest != expected[id][0] or view.get_node("Image").texture == null:
			return _fail("Wrong protected copy shown by standard keyboard commands: %s" % [n])
		if view.get_node("Image").texture.get_image().get_data() != expected[id][1] or view._records != expected[id][2]:
			return _fail("Keyboard switching changed displayed pixels or stored records")
		times.append([n, handler, presented])
	for i in 2:
		if FileAccess.get_file_as_bytes(paths[i]) != snapshot[i]:
			return _fail("Used the view and then altered archive bytes")
	var mode := DisplayServer.get_name()
	print("GSA_PRIVATE_TWO_COPY_KEYBOARD ", JSON.stringify([stock, mode, times]))
	await _tap(KEY_O)
	await _tap(KEY_ESCAPE)
	if not await _wait_for(BRIEFING):
		return _fail("Failed normal cleanup path")
	await process_frame
	print("GSA_PRIVATE_TWO_COPY_KEYBOARD_PASS 11")
	quit()
