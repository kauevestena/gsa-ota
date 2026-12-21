extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var scene := current_scene
	var settings := scene.get_node("HUD/StreetDisplaySettings")
	var effect := scene.get_node("StreetDisplayFilter")
	if effect.get_child_count()!=0 or effect.layer>=scene.get_node("HUD").layer or settings._box.visible:
		_fail("Default Street display must not allocate a shader or change the HUD."); return
	_key(KEY_F8,true)
	_key(KEY_F8,false)
	await process_frame
	if not settings._box.visible or root.gui_get_focus_owner()!=settings._sepia:
		_fail("F8 did not open keyboard-accessible display settings."); return
	_key(KEY_SPACE,true)
	_key(KEY_SPACE,false)
	await process_frame
	if not effect.sepia_enabled:
		_fail("Sepia option was not keyboard reachable."); return
	settings._dither.button_pressed=true
	settings._sepia.button_pressed=false
	if effect.sepia_enabled or not effect.dither_enabled or not effect._overlay.visible:
		_fail("Dither and Sepia options are not independent."); return
	_key(KEY_F8,true)
	_key(KEY_F8,false)
	await process_frame
	if settings._box.visible or root.gui_get_focus_owner()!=null:
		_fail("Closing display settings trapped keyboard focus."); return
	_key(KEY_ESCAPE,true)
	_key(KEY_ESCAPE,false)
	await scene_changed
	if current_scene.scene_file_path!="res://Title.tscn":
		_fail("Display settings consumed the usual return to Title."); return
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	if current_scene.get_node("StreetDisplayFilter").get_child_count()!=0:
		_fail("Display settings leaked into a new Street visit."); return
	print("GSA_OTA_PRIVATE_STREET_DISPLAY_SETTINGS_PASS")
	quit(0)

func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _fail(s: String) -> void:
	push_error(s)
	quit(1)
