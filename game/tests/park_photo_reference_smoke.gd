extends SceneTree

const OFFERS = preload("res://campaign/proc_parque_offers.json")
const STORY := "res://campaign/story_briefing.tscn"
const SCREEN := "res://campaign/story_geopedia.tscn"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var baseline := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	var fixture: Dictionary = OFFERS.data
	if fixture.scope != "original_optional_park_photo_commission" or int(fixture.review_offer_seed) != 0 			or fixture.offers.size() != 4 or fixture.city_review.size() != 6:
		return _fail("Missing the exact original Central Park reference")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not await _via_keyboard("StoryBriefing"): return
	await _key(KEY_ENTER)
	if not await _scene(STORY) or not await _via_keyboard("Geopedia"): return
	await _key(KEY_ENTER)
	if not await _scene(SCREEN) or not await _via_keyboard("Next"): return
	var panel := current_scene.get_node("Center/Content")
	for i in 12:
		await _key(KEY_ENTER)
	if not panel.get_node("Card").text.contains("Gimbalina") or panel.get_node("Forecast").visible:
		return _fail("This must start on the existing Park Sprint reference")
	if not await _via_keyboard("RelatedArticle"): return
	await _key(KEY_ENTER)
	var terms := [
		["85%", "Missing bench(es): 04", "Area below 85%", "Usable photos below 80%",
			"Privacy redaction missing", "Delivery format invalid"],
		["85%", "Banco(s) faltante(s): 04", "Área abaixo de 85%", "Fotos válidas abaixo de 80%",
			"Falta mascaramento", "Formato de entrega inválido"],
	]
	for loc in 2:
		var lang := "en-US" if loc == 0 else "pt-BR"
		if panel.get_node("Card").text != fixture.title[lang]:
			return _fail("The original localized commission title changed")
		if not await _via_keyboard("Forecast"): return
		for n in 6:
			var details: String = panel.get_node("Explanation").text
			if "01, 02, 04" not in details or terms[loc][n] not in details:
				return _fail("The prepared review case changed: %s / %d" % [lang, n])
			if n == 1 and ("99%" not in details or "01, 02, 03" not in details):
				return _fail("The 99 percent review must still miss the assigned bench")
			for field in ["Card", "Example", "Explanation", "Note", "Forecast", "Navigation", "RelatedArticle"]:
				if not root.get_visible_rect().encloses(panel.get_node(field).get_global_rect()):
					return _fail("Reference is outside the ordinary viewport: " + field)
			if n == 1 and not await _render_example(lang):
				return _fail("Could not save the original park photo example")
			await _key(KEY_ENTER)
		if loc == 0:
			if not await _via_keyboard("Language"): return
			await _key(KEY_ENTER)
	if not await _via_keyboard("RelatedArticle"): return
	await _key(KEY_ENTER)
	if panel.get_node("Card").text != "Desafio da Gimbalina" or panel.get_node("Forecast").visible 			or baseline != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
		return _fail("The prepared review triggered an activity or changed local data")
	print("GSA_OTA_ORIGINAL_PARK_PHOTO_REFERENCE_PASS 6 2")
	quit()

func _render_example(locale: String) -> bool:
	var output := OS.get_environment("GSA_OTA_PARK_PHOTO_RENDER_DIR")
	if output.is_empty():
		return true
	if DisplayServer.get_name() == "headless":
		return false
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return image != null and not image.is_empty() and image.get_size() == Vector2i(960, 540) \
		and image.save_png(output.path_join("park-photo-" + locale + ".png")) == OK


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
	await process_frame

func _scene(path: String) -> bool:
	for n in 40:
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			return true
		await process_frame
	_fail("Expected keyboard scene " + path)
	return false

func _via_keyboard(name_: String) -> bool:
	for n in 30:
		var owner := root.gui_get_focus_owner()
		if owner != null and String(owner.name) == name_:
			return true
		await _key(KEY_TAB)
	_fail("Could not reach " + name_)
	return false

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
