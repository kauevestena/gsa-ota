extends SceneTree
const Identity = preload("res://campaign/original_faction_visual_identity.json")
const Names = preload("res://campaign/sao_datum_faction_catalog.json")
var _capture := OS.get_environment("GSA_OTA_FACTION_IDENTITY_SCREEN")
func _initialize() -> void:
	_run.call_deferred()

func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame
	await process_frame

func _press(name: String) -> bool:
	for i in 12:
		var focus := root.gui_get_focus_owner()
		if focus != null and String(focus.name) == name:
			await _key(KEY_ENTER)
			return true
		await _key(KEY_TAB)
	printerr("Missing keyboard focus: ", name)
	quit(1)
	return false

func _scene(path: String) -> bool:
	for i in 60:
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			return true
		await process_frame
	printerr("Scene not reached: ", path)
	quit(1)
	return false

func _run() -> void:
	root.size = Vector2i(960,540)
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not await _press("StoryBriefing") or not await _scene("res://campaign/story_briefing.tscn"):
		return
	if not await _press("Geopedia") or not await _scene("res://campaign/story_geopedia.tscn"):
		return
	var panel := current_scene.get_node("Center/Content")
	for i in 10:
		if not await _press("Next"):
			return
	if panel.get_node("Heading").text != "Geopédia · 11/27" or not await _press("RelatedArticle"):
		quit(1)
		return
	if Identity.data.scope != "original_fictional_faction_visual_identity_reference_only" or Identity.data.factions.size() != 5:
		quit(1)
		return
	for i in 5:
		var row: Dictionary = Identity.data.factions[i]
		var name: Dictionary = Names.data.factions[i]
		for locale: String in ["en-US", "pt-BR"]:
			var palette: Control = panel.get_node("FactionPalette")
			var primary: ColorRect = palette.get_node("Primary")
			var secondary: ColorRect = palette.get_node("Secondary")
			var card: Label = panel.get_node("Card")
			var example: Label = panel.get_node("Example")
			var expl: Label = panel.get_node("Explanation")
			var note: Label = panel.get_node("Note")
			if row.id != name.id or card.text != name.name[locale] or not palette.visible or primary.color != Color(row.emblem.primary_hex) or secondary.color != Color(row.emblem.secondary_hex) \
					or not example.text.contains(row.code) or not example.text.contains(row.emblem.primary_hex) or not example.text.contains(row.emblem.secondary_hex) \
					or not expl.text.contains(row.emblem.key) or not expl.text.contains(", ".join(row.narrative_clue_keys)) or not expl.text.contains(", ".join(row.primary_region_ids)) \
					or not note.text.contains("No encounter" if locale == "en-US" else "Não inicia encontro") or not root.get_visible_rect().grow(-8).encloses(panel.get_global_rect()) \
					or not panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible:
				printerr("Wrong original palette, layout, or scope: ", row.id, " ", locale)
				quit(1)
				return
			if not _capture.is_empty() and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				var path := _capture.path_join("faction-" + row.id + "-" + locale + ".png")
				if root.get_texture().get_image().save_png(path) != OK:
					quit(1)
					return
			if not await _press("Language"):
				return
		if not await _press("Forecast"):
			return
	if panel.get_node("Card").text != Names.data.factions[0].name["en-US"] or not await _press("RelatedArticle"):
		quit(1)
		return
	if panel.get_node("FactionPalette").visible or panel.get_node("Forecast").visible or not panel.get_node("Example").text.contains("EasyMap Inc."):
		quit(1)
		return
	if not await _press("CalmPolicyReference"):
		return
	for locale: String in ["en-US", "pt-BR"]:
		var pt := locale == "pt-BR"
		var card: Label = panel.get_node("Card")
		var example: Label = panel.get_node("Example")
		var explanation: Label = panel.get_node("Explanation")
		var note: Label = panel.get_node("Note")
		if card.text != ("Cidade calma e contratos calmos" if pt else "Calm City and calm contracts") \
				or not example.text.contains("2 avisos" if pt else "2 queued cues") \
				or not example.text.contains("2,5 s" if pt else "2.5 s") \
				or not explanation.text.contains("0 avisos antigos" if pt else "0 old cues") \
				or not note.text.contains("Apenas consulta" if pt else "Prepared reference only") \
				or panel.get_node("FactionPalette").visible or panel.get_node("Forecast").visible \
				or panel.get_node("RelatedArticle").visible or not root.get_visible_rect().grow(-8).encloses(panel.get_global_rect()) \
				or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			printerr("Calm City prepared lesson layout, scope or translation mismatch ",locale)
			quit(1);return
		if not _capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(_capture.path_join("calm-policy-"+locale+".png")) != OK:
				quit(1);return
		if not await _press("Language"): return
	if not await _press("CalmPolicyReference") or not panel.get_node("Example").text.contains("EasyMap Inc."):
		quit(1);return
	print("GSA_OTA_CALM_POLICY_UI_PASS 2")
	if not await _press("Next"):
		return
	if panel.get_node("CalmPolicyReference").visible or panel.get_node("FactionPalette").visible or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
		quit(1)
		return
	print("GSA_OTA_ORIGINAL_FACTION_IDENTITY_PASS 5 10")
	quit()
