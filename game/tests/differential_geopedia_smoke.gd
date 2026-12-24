extends SceneTree
const SCREEN := "res://campaign/story_geopedia.tscn"
const STORY := "res://campaign/story_briefing.tscn"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(960, 540)
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not await _focus("StoryBriefing"): return
	await _key(KEY_ENTER)
	if not await _scene(STORY) or not await _focus("Geopedia"): return
	await _key(KEY_ENTER)
	if not await _scene(SCREEN): return
	var panel := current_scene.get_node("Center/Content")
	if not await _focus("Next"): return
	for i in 11: await _key(KEY_ENTER)
	if not await _focus("RelatedArticle"): return
	await _key(KEY_ENTER)
	if not _check(panel, "Base, DGNSS, RTK and PPK", "ten seconds", "", false): return
	var titles := [["DGNSS · base rental and recording", "DGNSS · aluguel e registro da base"],
		["DGNSS · rover range and fallback", "DGNSS · alcance e retorno do rover"],
		["PPK · log preflight and modeled sigma", "PPK · verificação do log e sigma modelado"],
		["PPK · independent controls and checks", "PPK · controles e checagens independentes"]]
	var examples := [["49 pays 0; balance 50 pays 20", "saldo 49 paga 0; saldo 50 paga 20"],
		["5000 m horizontal baseline", "horizontal de 5000 m"],
		["0.46875 m; phase sigma 0.06875 m", "0,46875 m; de fase 0,06875 m"],
		["D 2.108; (2, −2, 0) m gives D 6.325", "D 2,108; (2, −2, 0) m dá D 6,325"]]
	var explanations := [["missing observations remain missing", "observações ausentes continuam ausentes"],
		["Exactly 10 km", "Exatamente 10 km"],
		["within 2 s", "a até 2 s"], ["joint D exceeds 3.76", "D conjunto excede 3,76"]]
	for i in 4:
		if not await _focus("DifferentialExamples"): return
		await _key(KEY_ENTER)
		for lang in 2:
			if not _check(panel, titles[i][lang], examples[i][lang], explanations[i][lang], true): return
			var folder := OS.get_environment("GSA_OTA_DIFFERENTIAL_SCREEN")
			if not folder.is_empty():
				if DisplayServer.get_name() == "headless": return _bad("Need native worked-example screenshots")
				await RenderingServer.frame_post_draw
				var shot := root.get_texture().get_image()
				var locale := "en" if lang == 0 else "pt"
				if shot == null or shot.save_png(folder.path_join("differential-%d-%s.png" % [i + 1, locale])) != OK:
					return _bad("Could not save prepared differential example")
			if not await _focus("Language"): return
			await _key(KEY_ENTER)
	if not await _focus("DifferentialExamples"): return
	await _key(KEY_ENTER)
	if not _check(panel, "Base, DGNSS, RTK and PPK", "ten seconds", "", false): return
	if not await _focus("RelatedArticle"): return
	await _key(KEY_ENTER)
	if panel.get_node("Navigation/DifferentialExamples").visible: return _bad("Worked examples escaped the base article")
	await _key(KEY_ESCAPE)
	if not await _scene(STORY): return
	assert(files == DirAccess.get_files_at("user://") and dirs == DirAccess.get_directories_at("user://"))
	print("GSA_OTA_DIFFERENTIAL_GEOPEDIA_PASS 8")
	unload_current_scene()
	await process_frame
	quit()

func _check(panel: Node, title: String, phrase: String, explanation: String, worked: bool) -> bool:
	var button: Control = panel.get_node("Navigation/DifferentialExamples")
	var text: String = panel.get_node("Example").text + "\n" + panel.get_node("Explanation").text + "\n" + panel.get_node("Note").text
	if panel.get_node("Card").text != title or not phrase in text or (not explanation.is_empty() and not explanation in text):
		return _bad("Wrong article: " + title + " / " + text)
	if not button.visible or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible:
		return _bad("Unexpected forecast or missing examples button")
	for n in ["Heading", "Card", "Example", "Explanation", "Note", "Navigation", "Back", "RelatedArticle", "Navigation/DifferentialExamples"]:
		var control: Control = panel.get_node(n)
		if not root.get_visible_rect().grow(-12).encloses(control.get_global_rect()):
			return _bad("Article outside viewport: " + n + " " + str(control.get_global_rect()))
	if worked and not ("Prepared original model examples only" in text or "Exemplos preparados do modelo original" in text):
		return _bad("Missing read-only note")
	return true

func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await process_frame
	await process_frame

func _focus(name: String) -> bool:
	for i in 16:
		var focused := root.gui_get_focus_owner()
		if focused != null and focused.name == name: return true
		await _key(KEY_TAB)
	return _bad("Keyboard focus not found: " + name)

func _scene(path: String) -> bool:
	for i in 40:
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			return true
		await process_frame
	return _bad("Expected scene " + path)

func _bad(message: String) -> bool:
	printerr(message)
	quit(1)
	return false
