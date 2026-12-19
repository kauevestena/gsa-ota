extends SceneTree

const CATALOG := "res://campaign/projection_card_catalog.json"
const STORY := "res://campaign/story_briefing.tscn"
const SCREEN := "res://campaign/story_projection_cards.tscn"
const FIXTURE_SHA := "27805038979f297d9571f6aca5cd95a0fb9d9c9c356682984235bac17f1ec885"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if FileAccess.get_sha256(CATALOG) != FIXTURE_SHA:
		_fail("Catalog must equal the pinned shared F18 fixture")
		return
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not await _tabs_to("StoryBriefing", 3):
		return
	await _key(KEY_ENTER)
	if not await _scene(STORY) or not await _tabs_to("ProjectionCards", 5):
		return
	await _key(KEY_ENTER)
	if not await _scene(SCREEN):
		return
	var panel := current_scene.get_node("Center/Content")
	if not panel.get_node("Back").has_focus():
		_fail("Projection reference must initialize Back focus")
		return
	if not await _verify_language(panel, catalog.cards, "en-US"):
		return
	if not await _tabs_to("Language", 1):
		return
	await _key(KEY_ENTER)
	if not await _tabs_to("Next", 3) or not await _verify_language(panel, catalog.cards, "pt-BR"):
		return
	await _key(KEY_ESCAPE)
	if not await _scene(STORY) or not current_scene.get_node("Center/Content/Back").has_focus() \
			or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
		_fail("Reference navigation must restore Story without writing a save")
		return
	print("GSA_OTA_STORY_PROJECTION_CARDS_PASS")
	quit(0)


func _verify_language(panel: Node, cards: Array, locale: String) -> bool:
	var next: Button = panel.get_node("Navigation/Next")
	for row: Dictionary in cards:
		if panel.get_node("Card").text != row.title[locale] \
				or not panel.get_node("Application").text.ends_with(row.application[locale]) \
				or not panel.get_node("Distortion").text.ends_with(row.distortion[locale]):
			return _fail("Incorrect projection card text: %s %s" % [row.id, locale])
		for name: String in ["Heading", "Card", "Application", "Distortion", "Note", "Back",
				"Navigation/Previous", "Navigation/Next", "Navigation/Language"]:
			var control: Control = panel.get_node(name)
			if not root.get_visible_rect().grow(-12).encloses(control.get_global_rect()):
				return _fail("Projection text or control is outside the viewing area: " + name)
		var capture := OS.get_environment("GSA_OTA_PROJECTION_CARD_SCREEN")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(capture.path_join("%s-%s.png" % [row.id, locale])) != OK:
				return _fail("Could not capture projection card")
		if not next.has_focus() and not await _tabs_to("Next", 2):
			return false
		await _key(KEY_ENTER)
	return true


func _tabs_to(name: String, count: int) -> bool:
	for i in count:
		await _key(KEY_TAB)
	var focus := root.gui_get_focus_owner()
	return (focus != null and String(focus.name) == name) or _fail("Unexpected tab stop: " + name)


func _go_event(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _key(key: Key) -> void:
	_go_event(key, true)
	await process_frame
	_go_event(key, false)
	await process_frame
	await process_frame


func _scene(path: String) -> bool:
	for i in 40:
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			return true
		await process_frame
	return _fail("Expected scene: " + path)


func _fail(message: String) -> bool:
	printerr(message)
	quit(1)
	return false
