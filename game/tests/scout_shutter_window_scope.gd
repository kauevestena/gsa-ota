extends "res://tests/hist_01_photo_support_smoke.gd"
## Native-window checks for the temporary Scout shutter frame hold.

func _draw_then_idle() -> void:
	await RenderingServer.frame_post_draw
	await process_frame


func _run() -> void:
	if DisplayServer.get_name().to_lower() != "x11" or root.is_embedded():
		_fail("Run the shutter scope test in a rendered standalone X11 window")
		return
	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		_fail("Could not open normal title")
		return
	for i in 3:
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		_fail("Title did not open Story briefing")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		_fail("Story briefing did not open Scout")
		return
	var scene := current_scene
	var rid := root.get_viewport_rid()
	var visible_mode := RenderingServer.viewport_get_update_mode(rid)
	if visible_mode != RenderingServer.VIEWPORT_UPDATE_WHEN_VISIBLE and visible_mode != RenderingServer.VIEWPORT_UPDATE_ALWAYS:
		_fail("Unexpected standalone root mode")
		return
	scene._mark_shutter_dirty()
	scene._hold_presented_shutter_window()
	if scene._shutter_root.is_valid():
		_fail("A scene change without a presented frame must draw normally")
		return
	await _draw_then_idle()
	scene._hold_presented_shutter_window()
	if not _held(scene, rid):
		_fail("Stable Scout window did not hold")
		return
	scene._restore_shutter_window()
	scene._restore_shutter_window()
	if scene._shutter_root.is_valid() or RenderingServer.viewport_get_update_mode(rid) != visible_mode:
		_fail("Window mode was not restored exactly and idempotently")
		return
	scene._hold_presented_shutter_window()
	root.size_changed.emit()
	if scene._shutter_root.is_valid() or RenderingServer.viewport_get_update_mode(rid) != visible_mode:
		_fail("Resize did not immediately release the frame hold")
		return
	await _draw_then_idle()
	scene._hold_presented_shutter_window()
	root.focus_exited.emit()
	if scene._shutter_root.is_valid() or RenderingServer.viewport_get_update_mode(rid) != visible_mode:
		_fail("Focus loss did not restore the frame policy")
		return
	await _draw_then_idle()
	scene._hold_presented_shutter_window()
	root.visibility_changed.emit()
	if scene._shutter_root.is_valid() or RenderingServer.viewport_get_update_mode(rid) != visible_mode:
		_fail("Visibility changes must restore the frame policy")
		return
	await _draw_then_idle()
	scene._hold_presented_shutter_window()
	await _tap(KEY_T)
	if scene._shutter_root.is_valid() or RenderingServer.viewport_get_update_mode(rid) != visible_mode:
		_fail("Changing camera aim did not release the last displayed frame")
		return
	var foreign_mode := RenderingServer.VIEWPORT_UPDATE_WHEN_PARENT_VISIBLE
	await _draw_then_idle()
	RenderingServer.viewport_set_update_mode(rid, foreign_mode)
	scene._hold_presented_shutter_window()
	if scene._shutter_root.is_valid() or RenderingServer.viewport_get_update_mode(rid) != foreign_mode:
		_fail("Capture tried to take over a nonstandard window update mode")
		return
	RenderingServer.viewport_set_update_mode(rid, visible_mode)
	scene._hold_presented_shutter_window()
	if not _held(scene, rid):
		_fail("Unable to test a later renderer policy")
		return
	RenderingServer.viewport_set_update_mode(rid, foreign_mode)
	scene._restore_shutter_window()
	if RenderingServer.viewport_get_update_mode(rid) != foreign_mode:
		_fail("Capture overwrote a viewport policy changed by another owner")
		return
	RenderingServer.viewport_set_update_mode(rid, visible_mode)
	root.disable_3d = true
	scene._hold_presented_shutter_window()
	if scene._shutter_root.is_valid() or RenderingServer.viewport_get_update_mode(rid) != visible_mode:
		_fail("An opaque overlay should keep its own renderer policy")
		return
	root.disable_3d = false
	await _draw_then_idle()
	scene._hold_presented_shutter_window()
	if not _held(scene, rid):
		_fail("Unable to test scene-exit restoration")
		return
	if change_scene_to_file(BRIEFING) != OK or not await _wait_for(BRIEFING):
		_fail("Could not return to Story briefing")
		return
	if RenderingServer.viewport_get_update_mode(rid) != visible_mode:
		_fail("Scene exit left the main viewport held")
		return
	print("GSA_OTA_SCOUT_SHUTTER_WINDOW_SCOPE_PASS")
	quit()


func _held(scene: Node, rid: RID) -> bool:
	return scene._shutter_root.is_valid() and RenderingServer.viewport_get_update_mode(rid) == RenderingServer.VIEWPORT_UPDATE_DISABLED
