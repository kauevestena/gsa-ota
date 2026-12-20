extends SceneTree

const Practice := preload("res://campaign/hist_11_pavement_practice.gd")
const Idle := preload("res://campaign/static_reading_panel.gd")
const SCENE := "res://campaign/hist_11_pavement_practice.tscn"
const OFFICE := "res://campaign/hist_11_office_practice.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	if not await _go(SCENE):
		_fail("Pavement practice unavailable")
		return
	var first: Practice = current_scene
	var mode := OS.low_processor_usage_mode
	var timeout_usec := OS.low_processor_usage_mode_sleep_usec
	var first_idle := first.get_node_or_null("StaticReadingIdle")
	if first_idle == null or first_idle.get_script() != Idle or first_idle._owns:
		_fail("The static panel must not claim idle mode in the scripted run")
		return
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = 7919
	first_idle._enable_if_available()
	if not OS.low_processor_usage_mode or OS.low_processor_usage_mode_sleep_usec != Idle.SLEEP_USEC:
		_fail("Panel did not opt into idle rendering")
		return
	if first._results[0].size() != 3 or not first._results[1].is_empty():
		_fail("First entry must prepare only the visible case")
		return
	first.get_node("Center/Content/Examples/Wide").pressed.emit()
	var memorized := first._results
	if not memorized[0][0].contains("61/64") or not memorized[1][0].contains("60/64") 			or not memorized[1][1].contains("55–56 m"):
		_fail("Unexpected observations or recollection")
		return
	first.get_node("Center/Content/Back").pressed.emit()
	await scene_changed
	if OS.low_processor_usage_mode or OS.low_processor_usage_mode_sleep_usec != 7919:
		_fail("Leaving pavement practice must restore the original frame loop")
		return
	if current_scene.scene_file_path != OFFICE:
		_fail("Back did not return to Office")
		return
	current_scene.get_node("Center/Content/PavementPractice").pressed.emit()
	await scene_changed
	var again: Practice = current_scene
	OS.low_processor_usage_mode = true
	var inherited_idle := again.get_node("StaticReadingIdle")
	inherited_idle._enable_if_available()
	if inherited_idle._owns or OS.low_processor_usage_mode_sleep_usec != 7919:
		_fail("Panel must not override idle settings already owned by another mode")
		return
	if not is_same(again._results, memorized):
		_fail("Reentry did not retain the prepared summaries")
		return
	# Emulate an old cache for a different built-in fixture. Even poisoned
	# display text must not replace either current example on the next visit.
	set_meta(Practice.DISPLAY_MEMO, {"source": "old fixture", "lines": [
		PackedStringArray(["wrong", "wrong", "wrong"]), PackedStringArray(["wrong", "wrong", "wrong"])]})
	if not await _go(SCENE):
		_fail("Pavement practice could not reopen")
		return
	var changed: Practice = current_scene
	if not OS.low_processor_usage_mode or OS.low_processor_usage_mode_sleep_usec != 7919:
		_fail("Leaving the page altered idle settings the panel did not own")
		return
	OS.low_processor_usage_mode = mode
	OS.low_processor_usage_mode_sleep_usec = timeout_usec
	print("GSA_OTA_HIST11_PAVEMENT_IDLE_LIFECYCLE_PASS")
	if is_same(changed._results, memorized) or changed._results[0] != memorized[0] 			or not changed._results[1].is_empty():
		_fail("A different fixture's lines were retained")
		return
	changed.get_node("Center/Content/Examples/Wide").pressed.emit()
	if changed._results[1] != memorized[1] or files != DirAccess.get_files_at("user://") 			or dirs != DirAccess.get_directories_at("user://"):
		_fail("Repreparing changed the results or wrote player data")
		return
	print("GSA_OTA_HIST11_PAVEMENT_DISPLAY_MEMO_PASS")
	quit()


func _go(path: String) -> bool:
	if change_scene_to_file(path) != OK:
		return false
	await scene_changed
	return current_scene.scene_file_path == path


func _fail(message: String) -> void:
	printerr(message)
	quit(1)
