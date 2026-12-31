extends SceneTree
const CATALOG = preload("res://campaign/original_bilingual_glossary.json")
const SCREEN := "res://campaign/original_glossary.tscn"
const GEOPEDIA := "res://campaign/story_geopedia.tscn"
const STORY := "res://campaign/story_briefing.tscn"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not await _focus("StoryBriefing"): return
	await _tap(KEY_ENTER)
	if not await _scene(STORY) or not await _focus("Geopedia"): return
	await _tap(KEY_ENTER)
	if not await _scene(GEOPEDIA): return
	await _tap(KEY_G)
	if not await _scene(SCREEN): return
	var panel := current_scene.get_node("Center/Content")
	var rows: Array = CATALOG.data.entries
	if rows.size()!=31:
		_fail("Wrong source glossary size"); return
	for i in rows.size():
		for locale in [0,1]:
			if not await _check(panel,rows[i],i,locale): return
			if not await _focus("Language"): return
			await _tap(KEY_ENTER)
		if not await _focus("Next"): return
		await _tap(KEY_ENTER)
	if panel.get_node("TermId").text != rows[0].term_id:
		_fail("Glossary next did not wrap"); return
	if not await _focus("Previous"): return
	await _tap(KEY_ENTER)
	if panel.get_node("TermId").text != rows[-1].term_id:
		_fail("Glossary previous did not wrap"); return
	await _tap(KEY_ESCAPE)
	if not await _scene(GEOPEDIA): return
	if current_scene._topic != 0 or current_scene._language != 0 or files!=DirAccess.get_files_at("user://") or dirs!=DirAccess.get_directories_at("user://"):
		_fail("Glossary altered the reader or save"); return
	if not await _focus("Next"): return
	await _tap(KEY_ENTER)
	if not await _focus("Language"): return
	await _tap(KEY_ENTER)
	await _tap(KEY_G)
	if not await _scene(SCREEN): return
	if current_scene._language != 1:
		_fail("Glossary did not inherit the chosen language"); return
	await _tap(KEY_ESCAPE)
	if not await _scene(GEOPEDIA): return
	if current_scene._topic != 1 or current_scene._language != 1 or files!=DirAccess.get_files_at("user://") or dirs!=DirAccess.get_directories_at("user://"):
		_fail("Glossary did not return to the original topic and locale"); return
	print("GSA_OTA_ORIGINAL_BILINGUAL_GLOSSARY_PASS 31 62")
	quit()

func _check(panel: Node,row: Dictionary,index: int,locale: int) -> bool:
	var pt := locale==1
	await process_frame
	if panel.get_node("TermId").text!=row.term_id or panel.get_node("Term").text!=(row.pt_BR if pt else row.en_US) \
			or panel.get_node("Definition").text!=(row.definition_pt_BR if pt else row.definition_en_US) \
			or panel.get_node("Usage").text!=("Nota original: " if pt else "Original usage note (PT-BR): ")+row.usage_note \
			or not panel.get_node("Heading").text.ends_with("%d/31"%(index+1)):
		return _fail("Original bilingual reference mismatch at "+row.term_id)
	for node: Control in panel.get_children():
		if node.visible and not root.get_visible_rect().encloses(node.get_global_rect()):
			return _fail("Glossary layout overflow: "+row.term_id+" "+str(node.name))
	var output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if DisplayServer.get_name() != "headless" and not output.is_empty() and ((row.term_id=="dgnss" and not pt) or (row.term_id=="density" and pt)):
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.is_empty() or image.save_png(output.path_join("original-glossary-"+row.term_id+("-pt" if pt else "-en")+".png"))!=OK:
			return _fail("Could not capture glossary reference page")
	return true

func _focus(target: String) -> bool:
	for i in 16:
		var owner := root.gui_get_focus_owner()
		if owner != null and String(owner.name)==target: return true
		await _tap(KEY_TAB)
	return _fail("No keyboard focus for "+target)

func _tap(key: Key) -> void:
	for pressed in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=key
		event.physical_keycode=key
		event.pressed=pressed
		Input.parse_input_event(event)
		await process_frame
	await process_frame

func _scene(path: String) -> bool:
	for i in 60:
		if current_scene!=null and current_scene.scene_file_path==path:
			await process_frame
			return true
		await process_frame
	return _fail("Expected "+path)

func _fail(message: String) -> bool:
	printerr(message)
	quit(1)
	return false
