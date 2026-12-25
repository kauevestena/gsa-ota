extends SceneTree
## Drives the ordinary title, the optional briefing and the unchanged
## Ordinary/Calm training entry through keyboard events.

const TITLE := "res://Title.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
const FACADE_TUTORIAL = preload("res://campaign/hist01_original_tutorial_labels.json")
const FACADE_DIALOGUE := "res://campaign/hist_01_original_briefing.tscn"
const FACADE_ARCHIVE = preload("res://campaign/hist01_original_voices.json")
const FACADE_BRIEFING = preload("res://campaign/hist01_original_briefing.json")
const LESSON := "res://campaign/hist_01_control_lesson.tscn"
const REGIONAL := "res://campaign/regional_landmark_notes.tscn"
const SIGNS_BRIEFING := "res://campaign/hist_04_reference_briefing.tscn"
const SIGNS_ARCHIVE = preload("res://campaign/hist04_original_voices.json")
const BUS_BRIEFING := "res://campaign/hist_05_reference_briefing.tscn"
const BUS_CARD = preload("res://campaign/hist05_original_briefing.json")
const TUNNEL_BRIEFING := "res://campaign/hist_06_reference_briefing.tscn"
const RAIN_BRIEFING := "res://campaign/hist_08_reference_briefing.tscn"
const VIADUCT_FORM := "res://campaign/hist_07_viaduct_height_form.tscn"
const VIADUCT_PANELS := "res://campaign/hist_07_viaduct_panel_lesson.tscn"
const ViaductPanels := preload("res://science/viaduct_underside_panels.gd")
const FINALE_BRIEFING := "res://campaign/hist_11_reference_briefing.tscn"
const FINALE_CARD = preload("res://campaign/hist11_original_briefing.json")
const FINALE_PAD := "res://campaign/hist_11_pad_practice.tscn"
const FinalePad = preload("res://campaign/hist_11_pad_practice.gd")
const WORKS_CARD = preload("res://campaign/hist10_original_briefing.json")
const WORKS_PRACTICE := "res://campaign/hist_10_works_practice.tscn"
const Works = preload("res://campaign/hist_10_works_practice.gd")
const FieldPad = preload("res://campaign/hist_10_works_transfer.gd")
const UNIVERSITY_PRACTICE := "res://campaign/university_control_practice.tscn"
const UNIVERSITY := "res://campaign/university_offer_board.tscn"
const RECON := "res://campaign/hist_01_recon.tscn"
const Lesson := preload("res://campaign/hist_01_control_lesson.gd")
const TRAINING := "res://training/training.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _verify_reading_idle_scope():
		_fail("Static reading panels must restore processor settings before leaving")
		return
	if not await _open(TITLE):
		_fail("Could not open title")
		return
	var before := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	var street: Button = current_scene.get_node("Center/Content/Street")
	if not street.has_focus():
		_fail("Depot Quarter must retain launch focus")
		return
	for expected: String in ["Ordinary", "Calm", "StoryBriefing"]:
		await _tap(KEY_TAB)
		var focused := root.gui_get_focus_owner()
		if focused == null or focused.name != expected:
			_fail("Unexpected title tab stop: %s" % expected)
			return
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		_fail("Title keyboard route did not open the briefing")
		return
	if "--bus-reference-only" in OS.get_cmdline_user_args() or "--finale-locale-only" in OS.get_cmdline_user_args() \
			or "--works-locale-only" in OS.get_cmdline_user_args():
		for stop in 3:
			await _tap(KEY_TAB)
		if root.gui_get_focus_owner().name != "RegionalNotes":
			_fail("Regional notes must be reachable from Story")
			return
		await _tap(KEY_ENTER)
		if not await _wait_for(REGIONAL):
			_fail("Regional notes did not open")
			return
		if "--finale-locale-only" in OS.get_cmdline_user_args():
			if await _verify_finale_briefing(KEY_ESCAPE):
				quit()
		elif "--works-locale-only" in OS.get_cmdline_user_args():
			if await _verify_works_locales():
				quit()
		elif await _verify_bus_briefing(KEY_ESCAPE):
			quit()
		return
	var page := current_scene.get_node("Center/Content")
	var premise: String = page.get_node("Premise").text
	if not premise.contains("Gimbalina") or not premise.contains("Elias Anacleto") or \
			not premise.contains("grandmother") or not premise.contains("handcart") or \
			not premise.contains("outdated maps sustain land grabbing and clandestine construction") or \
			not page.get_node("MissionTitle").text.contains("HIST-01") or \
			page.get_node("Client").text != "City Hall · Old Center" or \
			page.get_node("Greeting").text != "Dona Clara: “Fresh coffee is brewed and contracts are posted.”" or \
			not page.get_node("Status").text.contains("not yet playable") or \
			not page.get_node("Back").has_focus():
		_fail("Briefing must describe canonical content and focus Back")
		return
	await process_frame
	for child: Control in page.get_children():
		if not root.get_visible_rect().grow(-12).encloses(child.get_global_rect()):
			_fail("Briefing item outside the viewport: %s" % child.name)
			return
	for button: BaseButton in page.find_children("*", "BaseButton"):
		if not root.get_visible_rect().grow(-12).encloses(button.get_global_rect()):
			_fail("Briefing button outside the viewport: %s" % button.name)
			return
		if button.name not in ["Back", "Recon", "ControlLesson", "RegionalNotes", "UniversityOffers", "ProjectionCards", "Geopedia", "SignsBriefing", "GoldenEggPractice", "GimbalinaPractice", "FacadeDialogue", "CampaignIntro"]:
			_fail("The briefing cannot offer enrollment or settlement")
			return
	await _tap(KEY_TAB)
	if not page.get_node("Recon").has_focus():
		_fail("Scout must retain the first tab stop from focused Back")
		return
	await _tap(KEY_TAB)
	if not page.get_node("ControlLesson").has_focus():
		_fail("The optional lesson must be reachable after Scout")
		return
	await _tap(KEY_ENTER)
	if not await _wait_for(LESSON) or not await _verify_control_lesson():
		_fail("The optional supporting lesson did not enforce its steps")
		return
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Lesson did not return to briefing's default focus")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(LESSON) or not _unrevealed_lesson(current_scene.get_node("Center/Content")):
		_fail("Re-entering the lesson did not reset the withheld state")
		return
	await _tap(KEY_ESCAPE)
	if not await _wait_for(BRIEFING):
		_fail("Could not leave unopened check with Esc")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		_fail("The old Scout keyboard entry changed")
		return
	await _tap(KEY_ESCAPE)
	if not await _wait_for(BRIEFING):
		_fail("Scout didn't return to briefing")
		return
	print("GSA_OTA_HIST01_CONTROL_LESSON_PASS")
	if not await _verify_facade_dialogue():
		return
	if not await _verify_regional_notes():
		return
	if not await _verify_university_board():
		return
	if not await _verify_signs_briefing(KEY_ESCAPE) or not await _verify_signs_briefing(KEY_ENTER):
		return
	await _tap(KEY_ESCAPE)
	if not await _wait_for(TITLE) or not current_scene.get_node("Center/Content/Street").has_focus():
		_fail("Escape did not return to the default title focus")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		_fail("Could not reopen briefing")
		return
	await _tap(KEY_ENTER)
	if not await _wait_for(TITLE):
		_fail("Could not activate the briefing's focused Back button")
		return
	if DirAccess.get_files_at("user://") != before or DirAccess.get_directories_at("user://") != dirs:
		_fail("Opening a briefing must not create a save")
		return
	for variant: String in ["ordinary", "calm"]:
		await _tap(KEY_TAB)
		if variant == "calm":
			await _tap(KEY_TAB)
		await _tap(KEY_ENTER)
		if not await _wait_for(TRAINING) or get_meta("survey_profile", "") != variant:
			_fail("Practice route changed for %s" % variant)
			return
		if not await _open(TITLE):
			_fail("Could not return to title for the next practice route")
			return
	print("GSA_OTA_STORY_BRIEFING_PASS")
	print("GSA_OTA_CAMPAIGN_PREMISE_PASS")
	quit()


func _verify_reading_idle_scope() -> bool:
	var previous := OS.low_processor_usage_mode
	var previous_usec := OS.low_processor_usage_mode_sleep_usec
	var valid := true
	for scene: String in [UNIVERSITY, REGIONAL]:
		OS.low_processor_usage_mode = false
		OS.low_processor_usage_mode_sleep_usec = 8147
		var panel := (load(scene) as PackedScene).instantiate()
		root.add_child(panel)
		var scope := panel.get_node("StaticReadingPanel")
		# Entry from CI or a replay must not lease the OS setting.
		valid = valid and not OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec == 8147
		# Exercise the normal graphical activation after its launch-mode guard.
		scope._enable_if_available()
		scope._enable_if_available()
		valid = valid and OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec == 2000
		panel.free()
		valid = valid and not OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec == 8147
		# A pre-existing low processor setting belongs to its caller.
		OS.low_processor_usage_mode = true
		panel = (load(scene) as PackedScene).instantiate()
		root.add_child(panel)
		panel.get_node("StaticReadingPanel")._enable_if_available()
		panel.free()
		valid = valid and OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec == 8147
	OS.low_processor_usage_mode = previous
	OS.low_processor_usage_mode_sleep_usec = previous_usec
	if valid:
		print("GSA_OTA_STATIC_READING_IDLE_SCOPE_PASS")
	return valid


func _verify_university_board() -> bool:
	for control: String in ["Recon", "ControlLesson", "RegionalNotes", "UniversityOffers"]:
		await _tap(KEY_TAB)
		var selected := root.gui_get_focus_owner()
		if selected == null or selected.name != control:
			_fail("University planning displaced an existing keyboard shortcut")
			return false
	await _tap(KEY_ENTER)
	if not await _wait_for(UNIVERSITY):
		_fail("The optional University reference did not open")
		return false
	var panel := current_scene.get_node("Center/Content")
	if not panel.get_node("Back").has_focus() or not panel.get_node("Scope").text.contains("separate from HIST-03") \
			or not panel.get_node("Note").text.contains("does not start") or not _offers_match(2, "A", "01, 02, 04", false):
		_fail("Wrong default University offer or campaign boundary")
		return false
	for item: Control in panel.get_children():
		if not root.get_visible_rect().grow(-12).encloses(item.get_global_rect()):
			_fail("University measure or control is clipped")
			return false
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not _offers_match(2, "A", "01, 02, 04", true):
		_fail("Bicycle should fit original seed 2")
		return false
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not _offers_match(3, "B", "05, 07, 08", true):
		_fail("Seed 3 changed its starter targets")
		return false
	await _tap(KEY_ENTER)
	if not _offers_match(7, "B", "05, 06, 07, 08", true):
		_fail("Seed 7 changed its four targets")
		return false
	await _tap(KEY_ENTER)
	if not _offers_match(8, "A", "01, 02, 03, 04", true):
		_fail("Seed 8 changed its four targets")
		return false
	# Preserve all existing keyboard controls while explicitly visiting the new practice button.
	for control: String in ["Practice", "RelativePractice", "Back", "Handcart"]:
		await _tap(KEY_TAB)
		var selected := root.gui_get_focus_owner()
		if selected == null or selected.name != control:
			_fail("University offer navigation lost a keyboard control: " + control)
			return false
	await _tap(KEY_ENTER)
	if not _offers_match(8, "A", "01, 02, 03, 04", false):
		_fail("Handcart should not fit original seed 8")
		return false
	for i in 2:
		await _tap(KEY_TAB)
	var added := [[1, "B", "06, 07, 08", true], [5, "B", "05, 06, 08", true],
		[17, "B", "05, 06, 07", true], [14, "A", "01, 03, 04", false],
		[32, "A", "02, 03, 04", false], [62, "A", "01, 02, 03", false]]
	for row in added:
		await _tap(KEY_ENTER)
		if not _offers_match(row[0], row[1], row[2], row[3]):
			_fail("Original University selection changed for seed %d" % row[0])
			return false
	await _tap(KEY_ENTER)
	if not _offers_match(2, "A", "01, 02, 04", false):
		_fail("Ten examples did not wrap back to the unchanged opener")
		return false
	await _tap(KEY_TAB)
	if root.gui_get_focus_owner().name != "Practice":
		_fail("University practice missing from keyboard tab order")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(UNIVERSITY_PRACTICE) or not await _verify_university_control_practice():
		_fail("University camera practice did not preserve the control/check boundary")
		return false
	await _tap(KEY_ESCAPE)
	if not await _wait_for(UNIVERSITY):
		_fail("Esc did not return from practice to the offer board")
		return false
	await _tap(KEY_ESCAPE)
	if not await _wait_for(BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("University planning did not return to the Story briefing")
		return false
	print("GSA_OTA_UNIVERSITY_OFFER_BOARD_PASS 10")
	return true


func _verify_university_control_practice() -> bool:
	var practice := current_scene
	var page := practice.get_node("Center/Content")
	var selection := page.get_node("Selection")
	var result: Label = page.get_node("Result")
	await process_frame
	for item: Control in page.get_children():
		if not root.get_visible_rect().grow(-12).encloses(item.get_global_rect()):
			return false
	if not selection.get_child(0).has_focus() or selection.get_child_count() != 3:
		return false
	for i in 3:
		if i < 2:
			await _tap(KEY_SPACE)
		await _tap(KEY_TAB)
	if not page.get_node("Actions/Adjust").has_focus():
		return false
	await _tap(KEY_ENTER)
	if not result.text.contains("Need all three") or is_finite(practice._after_px):
		return false
	# A second attempt with all three marks. Restore C through reverse tab.
	await _reverse_tab()
	if not selection.get_child(2).has_focus():
		return false
	await _tap(KEY_SPACE)
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not result.text.contains("Independent curb check") or not is_finite(practice._before_px) or not is_finite(practice._after_px) \
			or practice._before_px < 20.0 or practice._after_px > 1e-6:
		return false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var home := OS.get_environment("GSA_OTA_UNIVERSITY_REVIEW")
		if not home.is_empty():
			root.get_texture().get_image().save_png(home.path_join("university-control.png"))
	await _reverse_tab()
	await _tap(KEY_SPACE)
	if is_finite(practice._after_px) or result.text.contains("Independent curb check"):
		return false
	print("GSA_OTA_UNIVERSITY_CONTROL_PRACTICE_PASS")
	return true


func _reverse_tab() -> void:
	var press := InputEventKey.new()
	press.keycode = KEY_TAB
	press.physical_keycode = KEY_TAB
	press.shift_pressed = true
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame


func _offers_match(seed: int, loop: String, ids: String, eligible: bool) -> bool:
	var panel := current_scene.get_node("Center/Content")
	return panel.get_node("Offer").text.begins_with("Example seed %d · Loop %s" % [seed, loop]) \
		and panel.get_node("Targets").text == "Survey segments: " + ids \
		and panel.get_node("Eligibility").text.contains("fits this platform's level") == eligible


func _verify_facade_dialogue() -> bool:
	var before := DirAccess.get_files_at("user://")
	var folders := DirAccess.get_directories_at("user://")
	var entry: Button = current_scene.get_node("Center/Content/StoryExamples/FacadeDialogue")
	for step in 12:
		if entry.has_focus():
			break
		await _tap(KEY_TAB)
	if not entry.has_focus():
		_fail("Keyboard cannot reach the Commerce Street transcript")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(FACADE_DIALOGUE):
		_fail("Could not open the original Commerce Street dialogue")
		return false
	var card := current_scene.get_node("Center/Content")
	var names := [["Dona Clara", "Dona Clara", "Engineer Arnaldo"],
		["Dona Clara", "Dona Clara", "Engenheiro Arnaldo"]]
	if not card.get_node("Back").has_focus():
		_fail("The archive must start on Back")
		return false
	for lang in 2:
		await process_frame
		var locale := "en-US" if lang == 0 else "pt-BR"
		var fields := ["Proposal", "Preparation", "Discovery"]
		var original: Dictionary = FACADE_BRIEFING.data.locales[locale]
		if card.get_node("Heading").text != "HIST-01 · " + original.title \
				or card.get_node("Summary").text != original.summary:
			_fail("Original Commerce Street title or summary differs in " + locale)
			return false
		for i in fields.size():
			var row: Dictionary = FACADE_ARCHIVE.data.beats[i]
			if row.display_gate != "briefing" or card.get_node(fields[i]).text != "%s: %s" % [names[lang][i], row.text[locale]]:
				_fail("Original dialogue differs in " + locale)
				return false
		for child: Control in card.get_children():
			if not child.visible:
				continue
			if not root.get_visible_rect().grow(-12).encloses(child.get_global_rect()) \
					or child is BaseButton and child.name not in ["Language", "Procedure", "Back"] \
					or child is Label and (str(child.text).contains(FACADE_ARCHIVE.data.beats[3].text[locale]) \
					or str(child.text).contains(FACADE_ARCHIVE.data.beats[4].text[locale])):
				_fail("Archive does not fit or reports an unearned story event")
				return false
		var capture := OS.get_environment("GSA_OTA_COMMERCE_BRIEF_REVIEW")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var shot := "commerce-brief-en.png" if lang == 0 else "commerce-brief-pt.png"
			if root.get_texture().get_image().save_png(capture.path_join(shot)) != OK:
				_fail("Could not preserve the Commerce Street briefing in " + locale)
				return false
		for j in 5:
			if card.get_node("Procedure").has_focus():
				break
			await _tap(KEY_TAB)
		if not card.get_node("Procedure").has_focus():
			_fail("Original tutorial steps must be reachable by the same keyboard route")
			return false
		await _tap(KEY_ENTER)
		var target_nodes := fields + ["ProcedureFinish"]
		if card.get_node("Summary").visible:
			_fail("Tutorial guidance must not be confused with the contract summary")
			return false
		for j in target_nodes.size():
			var step: Label = card.get_node(target_nodes[j])
			if not step.visible or step.text != FACADE_TUTORIAL.data.steps[j].text[locale] \
					or not root.get_visible_rect().grow(-12).encloses(step.get_global_rect()):
				_fail("Original tutorial step is clipped or differs in " + locale)
				return false
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var snapshot := "commerce-tutorial-en.png" if lang == 0 else "commerce-tutorial-pt.png"
			if root.get_texture().get_image().save_png(capture.path_join(snapshot)) != OK:
				_fail("Could not preserve the tutorial steps in " + locale)
				return false
		await _tap(KEY_ENTER)
		if not card.get_node("Summary").visible or card.get_node("ProcedureFinish").visible \
				or card.get_node("Proposal").text != "%s: %s" % [names[lang][0], FACADE_ARCHIVE.data.beats[0].text[locale]]:
			_fail("Back to original dialogue did not restore the original content")
			return false
		for j in 5:
			if card.get_node("Back").has_focus():
				break
			await _tap(KEY_TAB)
		if not card.get_node("Back").has_focus():
			_fail("Back must remain reachable from tutorial steps")
			return false
		if lang == 0:
			await _tap(KEY_TAB)
			if not card.get_node("Language").has_focus():
				_fail("Language must be reachable by keyboard")
				return false
			await _tap(KEY_ENTER)
	await _tap(KEY_ESCAPE)
	if not await _wait_for(BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus() \
			or DirAccess.get_files_at("user://") != before or DirAccess.get_directories_at("user://") != folders:
		_fail("Archive return must leave saves and Story focus unchanged")
		return false
	print("GSA_OTA_HIST01_ORIGINAL_BRIEF_PASS 8")
	print("GSA_OTA_HIST01_ORIGINAL_LOCAL_SUMMARY_PASS 2")
	print("GSA_OTA_HIST01_ORIGINAL_TUTORIAL_LABELS_PASS 2")
	return true


func _verify_regional_notes() -> bool:
	var names := {
		"Port": ["Customs Wharf Pillar · Pilar da Alfândega do Porto",
			"Harbor Breakwater Mark · Marco do Quebra-Mar Portuário"],
		"Waterfront": ["Waterfront Tide Gauge Reference · Referência do Marégrafo da Orla",
			"Promenade Geodetic Obelisk · Obelisco Geodésico do Calçadão"],
		"Serra": ["Serra Triangulation Beacon · Farol de Triangulação da Serra",
			"Viaduct Control Monolith · Monólito de Controle do Viaduto"],
	}
	for close: Key in [KEY_ESCAPE, KEY_ENTER]:
		for stop in 3:
			await _tap(KEY_TAB)
		var focused := root.gui_get_focus_owner()
		if focused == null or focused.name != "RegionalNotes":
			_fail("The regional notes must be the third Tab stop from Story Back")
			return false
		await _tap(KEY_ENTER)
		if not await _wait_for(REGIONAL):
			_fail("Could not open the optional regional notes")
			return false
		var regional := current_scene.get_node("Center/Content")
		if not regional.get_node("Back").has_focus() or not regional.get_node("Intro").text.contains("do not mark"):
			_fail("Regional names are only a catalog and must offer a focused Back")
			return false
		for region: String in names:
			if regional.get_node(region).text != "\n".join(names[region]):
				_fail("Missing original bilingual names for " + region)
				return false
		for child: Control in regional.get_children():
			if not root.get_visible_rect().grow(-12).encloses(child.get_global_rect()):
				_fail("Regional item clipped: " + str(child.name))
				return false
		for button: BaseButton in regional.find_children("*", "BaseButton"):
			if not root.get_visible_rect().grow(-12).encloses(button.get_global_rect()) \
					or button.name not in ["Back", "BusBriefing", "TunnelBriefing", "RainBriefing", "SerraPractice", "WorksPractice", "FinaleBriefing", "ViaductForm", "ViaductPanels", "LandmarkDrill", "CoordinateArchive"]:
				_fail("Regional button clipped or offers a progression action: " + str(button.name))
				return false
		if not await _verify_bus_briefing(close) or not await _verify_tunnel_briefing(close) \
				or not await _verify_rain_briefing(close) or not await _verify_serra_practice(close) \
				or not await _verify_works_practice(close) \
				or not await _verify_finale_briefing(close) or not await _verify_viaduct_form(close) \
				or not await _verify_viaduct_panel_lesson(close):
			return false
		await _tap(close)
		if not await _wait_for(BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus():
			_fail("Closing regional notes must return to Story Back")
			return false
	print("GSA_OTA_REGIONAL_LANDMARK_NOTES_PASS")
	return true


func _verify_viaduct_form(close: Key) -> bool:
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	for stop in 7:
		await _tap(KEY_TAB)
	var focused := root.gui_get_focus_owner()
	if focused == null or focused.name != "ViaductForm":
		_fail("The viaduct exercise should follow the existing six regional choices.")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(VIADUCT_FORM):
		_fail("The optional viaduct form did not open.")
		return false
	var page := current_scene.get_node("Center/Content")
	await process_frame
	for child: Control in page.get_children():
		if not root.get_visible_rect().grow(-12).encloses(child.get_global_rect()):
			_fail("Viaduct form item clipped: " + str(child.name))
			return false
	var handoff: Label = page.get_node("Handoff")
	if not handoff.text.contains("within 8 m in 3D of either viaduct pad") \
			or not handoff.text.contains("only reviews protected scans") \
			or not handoff.text.contains("does not approve"):
		_fail("Viaduct briefing confused field offload with Office approval.")
		return false
	print("GSA_OTA_HIST07_OFFLOAD_HANDOFF_PASS")
	if not page.get_node("Back").has_focus():
		_fail("The viaduct form must initially focus Back.")
		return false
	var grid := page.get_node("HeightFields")
	var correct := ["100,8", "89.5765", "101", "89.7185", "101.2", "89.8605"]
	for i in correct.size():
		await _tap(KEY_TAB)
		focused = root.gui_get_focus_owner()
		if not focused is LineEdit or focused.get_parent() != grid or not focused.text.is_empty():
			_fail("Viaduct form is not keyboard reachable or reveals answers.")
			return false
		focused.text = correct[i]
	grid.get_node("V02h").text = "89.7185"
	grid.get_node("V02Orthometric").text = "101"
	await _tap(KEY_TAB)
	if not page.get_node("Check").has_focus():
		_fail("Viaduct form's check button is not after all six inputs.")
		return false
	await _tap(KEY_ENTER)
	if not page.get_node("Result").text.contains("same upload"):
		_fail("Swapped heights should instruct form-only rework.")
		return false
	grid.get_node("V02h").text = "101"
	grid.get_node("V02Orthometric").text = "89.7185"
	await _tap(KEY_ENTER)
	if not page.get_node("Result").text.contains("Height form passes"):
		_fail("The same form should pass after correcting h and H.")
		return false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var output := OS.get_environment("GSA_OTA_VIADUCT_FORM_REVIEW")
		if not output.is_empty():
			root.get_texture().get_image().save_png(output.path_join("viaduct-form.png"))
	if close == KEY_ENTER:
		await _tap(KEY_TAB)
		if not page.get_node("Back").has_focus():
			_fail("Viaduct form back button not keyboard reachable.")
			return false
	else:
		grid.get_node("V01h").grab_focus()
	await _tap(close)
	if not await _wait_for(REGIONAL) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Viaduct form did not return to the regional notes.")
		return false
	if files != DirAccess.get_files_at("user://") or directories != DirAccess.get_directories_at("user://"):
		_fail("Viaduct form should not create or replace campaign files.")
		return false
	print("GSA_OTA_HIST07_HEIGHT_PRACTICE_PASS swapped correction, independent height gate, no saves")
	return true


func _verify_viaduct_panel_lesson(close: Key) -> bool:
	var suite: Variant = JSON.parse_string(FileAccess.get_file_as_string(ViaductPanels.DATA))
	var truth: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hist_07_viaduct_panel_expected.json"))
	if not suite is Dictionary or not truth is Dictionary or suite.suite != ViaductPanels.SUITE \
			or suite.suite != truth.suite or suite.cases.size() != 8:
		_fail("Missing the original viaduct prepared panel cases.")
		return false
	for row: Dictionary in suite.cases:
		var got := ViaductPanels.review(ViaductPanels.prepared_rows(row))
		var want: Dictionary = truth.cases[row.id]
		var difference: Variant = got.get("relative_rmse_m")
		var reference: Variant = want.relative_rmse_m
		var counts_match: bool = got.plane_counts.size() == want.plane_counts.size()
		for i in got.plane_counts.size():
			counts_match = counts_match and got.plane_counts[i] == int(want.plane_counts[i])
		if not counts_match or got.absolute != want.absolute or got.relative != want.relative \
				or got.relative_pair_count != want.relative_pair_count or ((difference == null) != (reference == null)) \
				or (difference != null and absf(difference - reference) > 1e-12):
			_fail("Viaduct panel case drifted: %s %s" % [row.id, str(got)])
			return false
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	for tick in 8:
		await _tap(KEY_TAB)
	var focus := root.gui_get_focus_owner()
	if focus == null or focus.name != "ViaductPanels":
		_fail("The underside lesson should follow the separate form.")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(VIADUCT_PANELS):
		_fail("The underside panel lesson did not open.")
		return false
	var panel := current_scene.get_node("Center/Content")
	var cases := [["Bias", "Pass", "0.000 m"], ["Opposite", "Pass", "Fail · 0.240 m"], ["Missing", "Pass", "Not enough evidence"]]
	for case: Array in cases:
		await _tap(KEY_TAB)
		if not panel.get_node("Examples/" + case[0]).has_focus():
			_fail("Unexpected viaduct lesson keyboard order.")
			return false
		await _tap(KEY_ENTER)
		if not panel.get_node("Absolute").text.ends_with(case[1]) or not panel.get_node("Relative").text.contains(case[2]):
			_fail("The absolute and relative results should be independent.")
			return false
		await process_frame
		for child: Control in panel.get_children():
			if not root.get_visible_rect().grow(-12).encloses(child.get_global_rect()):
				_fail("Clipped underside lesson: " + str(child.name))
				return false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var output := OS.get_environment("GSA_OTA_VIADUCT_PANEL_REVIEW")
		if not output.is_empty():
			root.get_texture().get_image().save_png(output.path_join("viaduct-panels.png"))
	await _tap(KEY_TAB)
	if not panel.get_node("Grid").has_focus():
		_fail("Viaduct coverage must be reachable after the panel examples.")
		return false
	if close == KEY_ENTER:
		await _tap(KEY_TAB)
		if not panel.get_node("Back").has_focus():
			_fail("Viaduct panel lesson Back must be reachable.")
			return false
	else:
		await _tap(KEY_ENTER)
		if not await _wait_for("res://campaign/hist_07_viaduct_grid_lesson.tscn"):
			_fail("The coverage lesson must open with Enter.")
			return false
		await _tap(KEY_ESCAPE)
		if not await _wait_for(VIADUCT_PANELS) or not current_scene.get_node("Center/Content/Back").has_focus():
			_fail("Escaping coverage must return to the underside panel lesson.")
			return false
	await _tap(close)
	if not await _wait_for(REGIONAL) or files != DirAccess.get_files_at("user://") \
			or directories != DirAccess.get_directories_at("user://"):
		_fail("Prepared panel lesson should return without campaign writes.")
		return false
	print("GSA_OTA_VIADUCT_UNDERSIDE_LESSON_PASS 8 prepared cases, no delivery")
	return true


func _verify_works_locales() -> bool:
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	for i in 5:
		await _tap(KEY_TAB)
	if root.gui_get_focus_owner().name != "WorksPractice":
		_fail("No keyboard route to Ghost Construction")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(WORKS_PRACTICE):
		_fail("Could not open Ghost Construction with the keyboard")
		return false
	await _tap(KEY_TAB, true)
	if root.gui_get_focus_owner().name != "BriefingCard":
		_fail("The original briefing card is not reachable")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(Works.BRIEFING):
		_fail("Could not open the original briefing card")
		return false
	var page := current_scene.get_node("Center/Content")
	var button: Control = page.get_node("Language")
	if not button.has_focus():
		_fail("The original briefing language switch has no focus")
		return false
	for i in 3:
		var locale := "pt-BR" if i == 1 else "en-US"
		var original: Dictionary = WORKS_CARD.data.locales[locale]
		if page.get_node("Heading").text != "HIST-10 · " + original.title or page.get_node("Summary").text != original.summary:
			_fail("Ghost Construction did not retain the original localized briefing")
			return false
		for part: Control in page.get_children():
			if not root.get_visible_rect().grow(-12).encloses(part.get_global_rect()):
				_fail("Bilingual worksite briefing item off screen: " + str(part.name))
				return false
		var destination := OS.get_environment("GSA_OTA_WORKS_BRIEFING_REVIEW")
		if i < 2 and not destination.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(destination.path_join(
					"works-brief-" + ("en" if i == 0 else "pt") + ".png")) != OK:
				_fail("Could not capture the original worksite language")
				return false
		if i < 2:
			await _tap(KEY_ENTER)
			await process_frame
	await _tap(KEY_ESCAPE)
	if not await _wait_for(WORKS_PRACTICE) or files != DirAccess.get_files_at("user://") \
			or directories != DirAccess.get_directories_at("user://"):
		_fail("Reading the worksite briefing modified campaign storage")
		return false
	print("GSA_OTA_HIST10_ORIGINAL_LOCAL_BRIEF_PASS 2")
	return true


func _verify_works_practice(close: Key) -> bool:
	var source := FileAccess.get_file_as_string(Works.DATA)
	var suite: Variant = JSON.parse_string(source)
	var truth: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hist_10_works_expected.json"))
	if not suite is Dictionary or not truth is Dictionary or suite.suite != truth.suite or suite.cases.size() != 8:
		_fail("Missing exact original worksite fixture pair")
		return false
	for row: Dictionary in suite.cases:
		if Works.review_prepared(row) != truth.reviews.get(row.id):
			_fail("Worksite fixture did not match original case: " + row.id)
			return false
	if not Works.review_prepared(suite.cases[0].merged({"covered":[1,0,0,0], "total":[0,0,0,0]}, true)).is_empty():
		_fail("Invalid worksite totals should not produce a review")
		return false
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	for i in 5:
		await _tap(KEY_TAB)
	var focused := root.gui_get_focus_owner()
	if focused == null or focused.name != "WorksPractice":
		_fail("The optional Ghost Construction practice displaced existing regional keyboard stops")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(WORKS_PRACTICE):
		_fail("Ghost Construction practice did not open")
		return false
	var page := current_scene.get_node("Center/Content")
	await process_frame
	for child: Control in page.get_children():
		if not root.get_visible_rect().grow(-12).encloses(child.get_global_rect()):
			_fail("Worksite practice item outside the viewport: " + str(child.name))
			return false
	if not page.get_node("Footer/Back").has_focus() or not page.get_node("Practice").text.contains("cannot start HIST-10") \
			or not page.get_node("Consequence").text.contains("opens van purchase, not ownership") \
			or not page.get_node("Consequence").text.contains("60 global reputation") \
			or not page.get_node("Consequence").text.contains("60,000 Coords base price"):
		_fail("The worksite reference is not read-only")
		return false
	var samples := [
		["Gap", "360/400", "Recollect the south"],
		["Even", "360/400", "Pass in this practice"],
		["Office", "400/400", "Office-only batch cannot replace"],
		["Field", "400/400", "Pass in this practice"],
	]
	for sample: Array in samples:
		await _tap(KEY_TAB)
		focused = root.gui_get_focus_owner()
		if focused == null or focused.name != sample[0]:
			_fail("Unexpected worksite practice focus")
			return false
		await _tap(KEY_ENTER)
		if not page.get_node("Totals").text.contains(sample[1]) or not page.get_node("Result").text.contains(sample[2]):
			_fail("Worksite practice displayed the wrong evidence for " + sample[0])
			return false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var output := OS.get_environment("GSA_OTA_WORKS_PRACTICE_REVIEW")
		if not output.is_empty():
			root.get_texture().get_image().save_png(output.path_join("works-practice.png"))
	await _tap(KEY_TAB)
	if not page.get_node("HeightChecks").has_focus():
		_fail("Height checks must be reachable after the Office examples")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(Works.HEIGHTS):
		_fail("The optional height-check comparison did not open")
		return false
	var heights := current_scene.get_node("Center/Content")
	if not heights.get_node("Back").has_focus():
		_fail("Height checks must start at Back")
		return false
	await _tap(KEY_TAB)
	if not heights.get_node("Examples/Bias").has_focus():
		_fail("Height bias example is not keyboard reachable")
		return false
	await _tap(KEY_ENTER)
	if not heights.get_node("Absolute").text.ends_with("Fail") or \
			not heights.get_node("Relative").text.contains("Pass · 0.000 m"):
		_fail("A common height bias should fail only the absolute check")
		return false
	await _tap(KEY_TAB)
	if not heights.get_node("Examples/Missing").has_focus():
		_fail("Missing evidence example is not keyboard reachable")
		return false
	await _tap(KEY_ENTER)
	if not heights.get_node("Absolute").text.ends_with("Pass") or \
			not heights.get_node("Relative").text.ends_with("Not enough evidence") or \
			not heights.get_node("Counts").text.contains("North 4"):
		_fail("Four north returns should leave adjacent differences unverified")
		return false
	await process_frame
	for child: Control in heights.get_children():
		if not root.get_visible_rect().grow(-12).encloses(child.get_global_rect()):
			_fail("Height lesson item outside the viewport: " + str(child.name))
			return false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var output := OS.get_environment("GSA_OTA_WORKS_PRACTICE_REVIEW")
		if not output.is_empty():
			root.get_texture().get_image().save_png(output.path_join("works-height-practice.png"))
	await _tap(KEY_TAB)
	await _tap(close)
	if not await _wait_for(WORKS_PRACTICE) or not current_scene.get_node("Center/Content/Footer/Back").has_focus():
		_fail("Height checks did not return to Office Back")
		return false
	print("GSA_OTA_PORT_WORKS_HEIGHT_PRACTICE_PASS")
	var office := current_scene.get_node("Center/Content")
	office.get_node("HeightChecks").grab_focus()
	await _tap(KEY_TAB)
	if not office.get_node("FieldPad").has_focus():
		_fail("Field-pad practice is not keyboard reachable")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(Works.FIELD_PAD) or not await _verify_field_pad_controls():
		_fail("Field-pad countdown, layout, or evidence is incorrect")
		return false
	await _tap(close)
	if not await _wait_for(WORKS_PRACTICE) or not current_scene.get_node("Center/Content/Footer/Back").has_focus():
		_fail("Field-pad practice did not return to Office Back")
		return false
	print("GSA_OTA_PORT_WORKS_FIELD_PAD_PRACTICE_PASS 13")
	await _tap(close)
	if not await _wait_for(REGIONAL) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Worksite practice did not restore regional Back focus")
		return false
	if files != DirAccess.get_files_at("user://") or directories != DirAccess.get_directories_at("user://"):
		_fail("Worksite practice wrote into the campaign data directory")
		return false
	print("GSA_OTA_PORT_WORKS_PRACTICE_PASS")
	print("GSA_OTA_GHOST_ORIGINAL_VAN_GATE_PASS")
	return true


func _verify_field_pad_controls() -> bool:
	# Byte-for-byte fixtures from gsa-spec@37290f938c5739dbeb6516455595b16559c3914b,
	# fixtures/hist-10-field-transfer/0.1.0. No staged re-pin of the full specification.
	var suite: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hist_10_field_transfer_inputs.json"))
	var truth: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hist_10_field_transfer_expected.json"))
	if not suite is Dictionary or not truth is Dictionary or suite.cases.size() != 13:
		return false
	for lesson: Dictionary in suite.cases:
		var state := {}
		var events := []
		for action: Dictionary in lesson.actions:
			var result := FieldPad.advance(state, suite.defaults.merged(action, true))
			state = result.state
			events.append(result.event)
		if events != truth.events.get(lesson.id):
			return false
	var page := current_scene.get_node("Center/Content")
	if not page.get_node("Back").has_focus():
		return false
	await _tap(KEY_TAB)
	if not page.get_node("Examples/Transfer").has_focus():
		return false
	await _tap(KEY_ENTER)
	if not page.get_node("Elapsed").text.contains("2 seconds remain") or not page.get_node("Result").text.contains("does not protect"):
		return false
	await _tap(KEY_TAB)
	if not page.get_node("Examples/Moved").has_focus():
		return false
	await _tap(KEY_ENTER)
	if not page.get_node("Result").text.contains("returns stay pending") or not page.get_node("NoCredit").text.contains("Nothing is uploaded"):
		return false
	await process_frame
	for child: Control in page.get_children():
		if not root.get_visible_rect().grow(-12).encloses(child.get_global_rect()):
			return false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var path := OS.get_environment("GSA_OTA_WORKS_PRACTICE_REVIEW")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path.path_join("works-transfer-practice.png"))
	await _tap(KEY_TAB)
	return page.get_node("Back").has_focus()


func _verify_bus_briefing(close: Key) -> bool:
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	await _tap(KEY_TAB)
	var next := root.gui_get_focus_owner()
	if next == null or next.name != "BusBriefing":
		_fail("Regional Back must have a keyboard route to the original briefing")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(BUS_BRIEFING):
		_fail("The original Bus Corridor briefing did not open")
		return false
	var card := current_scene.get_node("Center/Content")
	if not card.get_node("Back").has_focus() or not card.get_node("Status").text.contains("Not playable"):
		_fail("The original Bus Corridor notice looked like a starting control")
		return false
	if not card.get_node("Heading").text.contains("Bus Corridor 360°") \
			or not card.get_node("Objective").text.begins_with("Mestre Bastos: City Hall") \
			or not card.get_node("Objective").text.contains("six blue bus-stop signs") \
			or not card.get_node("Acquisition").text.begins_with("Dona Clara:") \
			or not card.get_node("Acquisition").text.contains("10:00 until before 16:00") \
			or not card.get_node("Technique").text.begins_with("Arnaldo:") \
			or not card.get_node("Technique").text.contains("six-face panoramas") \
			or not card.get_node("Inventory").text.begins_with("Inspector Bia:") \
			or not card.get_node("Limit").text.contains("Kombi purchase at 20 City Hall reputation") \
			or not card.get_node("Inventory").text.contains("90% usable stop-bearing photos") \
			or not card.get_node("Limit").text.contains("not the full corridor delivery"):
		_fail("The original City Hall assignment or intermediate scope was lost")
		return false
	var clocks: String = card.get_node("Acquisition").text
	if not clocks.contains("30 game hours") or not clocks.contains("expires after 36") \
			or not clocks.contains("The lane reopens daily; the deadline does not reset"):
		_fail("The original elapsed contract clock must be distinct from repeating lane hours")
		return false
	for node: Control in card.get_children():
		if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
			_fail("Clipped briefing control: " + str(node.name))
			return false
	for button: BaseButton in card.find_children("*", "BaseButton"):
		if not root.get_visible_rect().grow(-12).encloses(button.get_global_rect()) \
				or button.name not in ["Back", "BusLayout", "Language", "BusScope", "BusRange"]:
			_fail("Clipped button or unexpected mission control: " + str(button.name))
			return false
	if card.get_node("Summary").text != BUS_CARD.data.locales["en-US"].summary:
		_fail("Original English mission summary missing")
		return false
	var capture := OS.get_environment("GSA_OTA_BUS_BRIEF_REVIEW")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(capture) != OK:
			_fail("Bus Corridor briefing screenshot failed")
			return false
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	if not card.get_node("Options/Language").has_focus():
		_fail("Briefing language switch missing from keyboard order")
		return false
	await _tap(KEY_ENTER)
	if card.get_node("Heading").text != "HIST-05 · " + BUS_CARD.data.locales["pt-BR"].title \
			or card.get_node("Summary").text != BUS_CARD.data.locales["pt-BR"].summary \
			or not card.get_node("Status").text.contains("Não jogável") \
			or not card.get_node("Acquisition").text.contains("10h até antes das 16h") \
			or not card.get_node("Acquisition").text.contains("após 36") \
			or not card.get_node("Limit").text.contains("não libera nada"):
		_fail("Portuguese briefing lost original content or read-only scope")
		return false
	for node: Control in card.get_children():
		if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
			_fail("Clipped Portuguese briefing: " + str(node.name))
			return false
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(capture.get_basename() + "-pt.png") != OK:
			_fail("Could not capture the Portuguese bus briefing")
			return false
	await _tap(KEY_ENTER)
	if card.get_node("Heading").text != "HIST-05 · " + BUS_CARD.data.locales["en-US"].title:
		_fail("English was not restored in the same briefing")
		return false
	await _tap(KEY_TAB)
	if not card.get_node("Options/BusScope").has_focus():
		_fail("Read-only image fraction exercise is not keyboard reachable")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for("res://campaign/hist_05_scope_practice.tscn"):
		_fail("Image fraction exercise did not open")
		return false
	await _tap(KEY_ESCAPE)
	if not await _wait_for(BUS_BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Image fraction practice did not restore the parent briefing")
		return false
	card = current_scene.get_node("Center/Content")
	await _tap(KEY_TAB)
	if not card.get_node("Options/BusLayout").has_focus():
		_fail("Original lane layout is not keyboard reachable")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for("res://campaign/hist_05_reference_layout.tscn"):
		_fail("Original lane layout did not open")
		return false
	var view := current_scene.get_node("Center/Content")
	if not view.get_node("Back").has_focus() or not view.get_node("Status").text.contains("Not a playable"):
		_fail("Original lane diagram acted like a mission control")
		return false
	for child: Control in view.get_children():
		if not root.get_visible_rect().grow(-12).encloses(child.get_global_rect()):
			_fail("Original lane diagram clipped")
			return false
	var layout_image := OS.get_environment("GSA_OTA_BUS_LAYOUT_CAPTURE")
	if not layout_image.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(layout_image) != OK:
			_fail("Could not capture original Bus layout")
			return false
	await _tap(close)
	if not await _wait_for(BUS_BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Original lane layout did not restore parent Back")
		return false
	print("GSA_OTA_HIST05_ORIGINAL_LAYOUT_PRACTICE_PASS")
	await _tap(close)
	if not await _wait_for(REGIONAL) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Leaving the Bus Corridor briefing must return to regional Back")
		return false
	if files != DirAccess.get_files_at("user://") or directories != DirAccess.get_directories_at("user://"):
		_fail("The reference briefing changed save files")
		return false
	print("GSA_OTA_HIST05_DELIVERY_CLOCK_BRIEF_PASS")
	print("GSA_OTA_HIST05_REFERENCE_VOICES_PASS 4")
	print("GSA_OTA_HIST05_REFERENCE_BRIEF_PASS")
	print("GSA_OTA_HIST05_ORIGINAL_LOCAL_BRIEF_PASS 2")
	return true


func _verify_signs_briefing(close: Key) -> bool:
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	for ignored in 7:
		await _tap(KEY_TAB)
	var focused := root.gui_get_focus_owner()
	if focused == null or focused.name != "SignsBriefing":
		_fail("Avenue Traffic Signs reference is not reachable from Story")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(SIGNS_BRIEFING):
		_fail("Could not open the original signs briefing")
		return false
	await process_frame
	var card := current_scene.get_node("Center/Content")
	if not card.get_node("Back").has_focus() or not card.get_node("Status").text.contains("Not playable") \
			or not card.get_node("Proposal").text.begins_with("Arnaldo: City Hall") \
			or not card.get_node("Proposal").text.contains("Commerce Avenue (Avenida do Comércio)") \
			or not card.get_node("Preparation").text.begins_with("Dona Clara:") \
			or not card.get_node("Discovery").text.contains("oblique view") \
			or not card.get_node("Correction").text.begins_with("Inspector Bia:") \
			or not card.get_node("Delivery").text.contains("purchase, not ownership"):
		_fail("Original signs speakers, street name or field and delivery facts changed")
		return false
	for node: Control in card.get_children():
		if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()) \
				or node is BaseButton and node.name != "Back":
			_fail("Avenue Traffic Signs text is clipped or offers gameplay: %s %s" % [node.name, node.get_global_rect()])
			return false
	var capture := OS.get_environment("GSA_OTA_SIGNS_BRIEF_REVIEW")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(capture) != OK:
			_fail("Could not capture the signs briefing")
			return false
	if close == KEY_ENTER and not await _verify_signs_archive(card):
		return false
	await _tap(close)
	if not await _wait_for(BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus() \
			or DirAccess.get_files_at("user://") != files or DirAccess.get_directories_at("user://") != dirs:
		_fail("Signs reference did not restore Story focus or changed save state")
		return false
	if close == KEY_ENTER:
		print("GSA_OTA_HIST04_SIGNS_VOICES_BRIEF_PASS 3")
	return true


func _verify_signs_archive(card: Node) -> bool:
	var original: Button = card.get_node("ArchiveOptions/Original")
	var language: Button = card.get_node("ArchiveOptions/Language")
	var back: Button = card.get_node("Back")
	var overview: String = card.get_node("Proposal").text
	if not original.visible or language.visible or not await _sign_focus(original):
		_fail("Original signs dialogue is not reachable by keyboard")
		return false
	await _tap(KEY_ENTER)
	for locale: String in ["en-US", "pt-BR"]:
		var pt := locale == "pt-BR"
		var expected_names := ["Engenheiro Arnaldo" if pt else "Engineer Arnaldo",
			"Dona Clara", "Engenheiro Arnaldo" if pt else "Engineer Arnaldo",
			"Inspetora Bia" if pt else "Inspector Bia"]
		var fields := ["Proposal", "Preparation", "Discovery", "Correction"]
		var visible_text := ""
		for i in fields.size():
			var cue: Dictionary = SIGNS_ARCHIVE.data.beats[i]
			var label: Label = card.get_node(fields[i])
			if label.text != "%s: %s" % [expected_names[i], cue.text[locale]] or not cue.previewable:
				_fail("Avenue dialogue copy or speaker changed: %s" % [fields[i]])
				return false
			visible_text += label.text
		if card.get_node("Delivery").visible or visible_text.contains(SIGNS_ARCHIVE.data.beats[4].text[locale]) \
				or not card.get_node("Status").text.contains("Não jogável" if pt else "Not playable") \
				or not language.visible or not _sign_archive_layout(card):
			_fail("Preview exposes an outcome, or its text escaped the viewport")
			return false
		if not pt:
			if not await _sign_focus(language):
				return false
			await _tap(KEY_ENTER)
	if not await _sign_focus(original):
		return false
	await _tap(KEY_ENTER)
	if language.visible or not card.get_node("Delivery").visible or card.get_node("Proposal").text != overview \
			or not _sign_archive_layout(card) or not await _sign_focus(back):
		_fail("Field briefing did not restore intact")
		return false
	print("GSA_OTA_HIST04_ORIGINAL_BRIEF_PASS 8")
	return true


func _sign_focus(button: Button) -> bool:
	for i in 5:
		if button.has_focus():
			return true
		await _tap(KEY_TAB)
	_fail("Signs keyboard focus did not reach " + button.name)
	return false


func _sign_archive_layout(card: Node) -> bool:
	var bounds := root.get_visible_rect().grow(-12)
	var archive_open: bool = card.get_node("ArchiveOptions/Language").visible
	var optional: Button = card.get_node("ArchiveOptions/OptionalSignPairs")
	if optional.visible == archive_open or optional.text != "Optional signage · 3D checks":
		return false
	var allowed := ["Original", "Language", "Back"] if archive_open else ["Original", "Back", "OptionalSignPairs"]
	for item: Control in card.find_children("*", "Control", true, false):
		if not item.is_visible_in_tree():
			continue
		if not bounds.encloses(item.get_global_rect()) \
				or item is BaseButton and item.name not in allowed:
			return false
	return true


func _verify_tunnel_briefing(close: Key) -> bool:
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	var next := root.gui_get_focus_owner()
	if next == null or next.name != "TunnelBriefing":
		_fail("Regional Back must offer a keyboard route to the original tunnel briefing")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(TUNNEL_BRIEFING):
		_fail("The original Harbor Tunnel briefing did not open")
		return false
	var card := current_scene.get_node("Center/Content")
	if not card.get_node("Back").has_focus() or not card.get_node("Status").text.contains("Not playable"):
		_fail("The tunnel reference must not look like a mission start")
		return false
	var expected := {
		"Status": ["Original University commission"],
		"Cast": ["Dona Clara leads", "Arnaldo explains the technique", "Inspector Bia handles corrections"],
		"Objective": ["200 m", "Kombi LiDAR", "no GNSS fixes"],
		"Acquisition": ["both orange portal platforms", "zero-velocity update at each", "blue central platform"],
		"Coverage": ["protected LiDAR", "90% of useful 2 m grid cells", "Mean density must also reach 5 returns per m²"],
		"Vertical": ["three independent plates separately", "needs valid returns", "vertical RMSE of 0.20 m or less"],
		"RelativeHeight": ["Separate height-difference check", "at least five distinct valid returns",
			"two signed adjacent differences", "with their references", "0.10 m or less",
			"Four good returns can pass a plate’s own check", "cannot supply a height"],
		"Limit": ["does not start a job, grant a Kombi, or unlock the tunnel"],
	}
	for name: String in expected:
		for phrase: String in expected[name]:
			if not card.get_node(name).text.contains(phrase):
				_fail("Missing original tunnel requirement: " + phrase)
				return false
	if card.get_node("Vertical").text.contains("five"):
		_fail("The five-return requirement belongs only to the relative height estimate")
		return false
	for node: Control in card.get_children():
		if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()) \
				or node is BaseButton and node.name != "Back":
			_fail("Clipped tunnel briefing or unexpected mission control: " + str(node.name))
			return false
	await _tap(close)
	if not await _wait_for(REGIONAL) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Leaving the tunnel briefing must return to regional Back")
		return false
	if files != DirAccess.get_files_at("user://") or directories != DirAccess.get_directories_at("user://"):
		_fail("The tunnel reference changed save files")
		return false
	print("GSA_OTA_HIST06_ORIGINAL_SPEAKERS_PASS 3")
	print("GSA_OTA_HIST06_REFERENCE_BRIEF_PASS")
	print("GSA_OTA_HIST06_VERTICAL_GATES_BRIEF_PASS")
	return true


func _verify_rain_briefing(close: Key) -> bool:
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	for name: String in ["BusBriefing", "TunnelBriefing", "RainBriefing"]:
		await _tap(KEY_TAB)
		var focused := root.gui_get_focus_owner()
		if focused == null or focused.name != name:
			_fail("Unexpected rainy-night reference tab stop: " + name)
			return false
	await _tap(KEY_ENTER)
	if not await _wait_for(RAIN_BRIEFING):
		_fail("The Night of Rain briefing did not open")
		return false
	var card := current_scene.get_node("Center/Content")
	if not card.get_node("Back").has_focus() or not card.get_node("Status").text.contains("Not playable"):
		_fail("Night of Rain must appear as read-only, with Back focused")
		return false
	var requirements := {
		"Objective": ["City Hall", "Inspector Bia", "pickup", "21:00 in rain"],
		"Acquisition": ["Calm City removes hostile interruptions", "not the rain"],
		"Filter": ["Offload in the field", "protected observations", "intensity and nearby returns", "not hidden weather labels"],
		"Rework": ["reprocess the same protected upload", "recollect them and upload again"],
		"Limit": ["does not start Night of Rain", "change the weather", "grant a reward"],
	}
	for name: String in requirements:
		for phrase: String in requirements[name]:
			if not card.get_node(name).text.contains(phrase):
				_fail("Missing original Night of Rain requirement: " + phrase)
				return false
	await process_frame
	for node: Control in card.get_children():
		if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()) \
				or (node is BaseButton and node.name not in ["Back", "RainLayout", "RainFilter", "RainRanges", "RainDeadline"]):
			_fail("Clipped rain reference or unexpected mission control: " + str(node.name))
			return false
	await _tap(KEY_TAB)
	if root.gui_get_focus_owner() != card.get_node("RainLayout"):
		_fail("Original avenue reference is not reachable by keyboard")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for("res://campaign/hist_08_reference_layout.tscn"):
		_fail("Original Night of Rain layout did not open")
		return false
	var layout := current_scene.get_node("Center/Content")
	await process_frame
	for node: Control in layout.get_children():
		if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()) \
				or (node is BaseButton and node.name != "Back"):
			_fail("Clipped original avenue or unexpected control: " + str(node.name))
			return false
	if not layout.get_node("Back").has_focus() or not layout.get_node("Status").text.contains("Not a playable") \
			or not layout.get_node("Summary").text.contains("outer upload pads lie outside"):
		_fail("The original avenue must be a read-only reference")
		return false
	var capture := OS.get_environment("GSA_OTA_RAIN_LAYOUT_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame == null or frame.save_png(capture) != OK:
			_fail("Could not save the original avenue layout")
			return false
	await _tap(close)
	if not await _wait_for(RAIN_BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Original avenue did not restore focus on the briefing")
		return false
	print("GSA_OTA_HIST08_ORIGINAL_LAYOUT_PRACTICE_PASS")
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	if root.gui_get_focus_owner() == null or root.gui_get_focus_owner().name != "RainFilter":
		_fail("Rain filter practice is not reachable by keyboard")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for("res://campaign/hist_08_filter_practice.tscn"):
		_fail("Rain filter practice did not open")
		return false
	var exercise := current_scene.get_node("Center/Content")
	var raw: String = exercise.get_node("Raw").text
	var result: Label = exercise.get_node("Result")
	if not exercise.get_node("Controls/Off").has_focus() or not result.text.contains("prediction"):
		_fail("Practice must begin with prediction and focus, not a result")
		return false
	await _tap(KEY_ENTER)
	var unfiltered := result.text
	if not unfiltered.contains("7 raw · 0 removed by recipe · 2 outside crop") or not unfiltered.contains("A, D, E, F, G"):
		_fail("Unexpected unfiltered rain practice result")
		return false
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not result.text.contains("7 raw · 3 removed by recipe · 0 outside crop") \
			or not result.text.contains("A, D, E, F.") or not exercise.get_node("Explanation").text.contains("dim neighbors"):
		_fail("Unexpected filtered rain practice result")
		return false
	await process_frame
	for node: Control in exercise.get_children():
		if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
			_fail("Rain filter practice clipped: " + str(node.name))
			return false
	var filter_capture := OS.get_environment("GSA_OTA_RAIN_FILTER_CAPTURE")
	if not filter_capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.save_png(filter_capture) != OK:
			_fail("Could not save the Rain filter lesson")
			return false
	await _tap(KEY_TAB, true)
	await _tap(KEY_ENTER)
	if result.text != unfiltered or exercise.get_node("Raw").text != raw:
		_fail("Switching recipes did not start from identical raw returns")
		return false
	if close == KEY_ENTER:
		await _tap(KEY_TAB, true)
		if not exercise.get_node("Controls/Back").has_focus():
			_fail("Rain filter Back is not reachable from either filter control")
			return false
	await _tap(close)
	if not await _wait_for(RAIN_BRIEFING):
		_fail("Rain filter did not return to the briefing")
		return false
	print("GSA_OTA_HIST08_RAIN_FILTER_PRACTICE_PASS")
	await _tap(close)
	if not await _wait_for(REGIONAL) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Night of Rain reference did not restore regional Back focus")
		return false
	if files != DirAccess.get_files_at("user://") or directories != DirAccess.get_directories_at("user://"):
		_fail("Night of Rain reference changed save files")
		return false
	print("GSA_OTA_HIST08_REFERENCE_BRIEF_PASS")
	return true


func _check_original_finale_locales(card: Control) -> bool:
	var fixture: Dictionary = FINALE_CARD.data
	if fixture.mission != "HIST-11" or fixture.scope != "original_localized_briefing_only":
		_fail("The original finale title and summary must be read-only")
		return false
	for i in 8:
		if card.get_node("Practice/Language").has_focus():
			break
		await _tap(KEY_TAB)
	if not card.get_node("Practice/Language").has_focus():
		_fail("The original finale language switch is not keyboard reachable")
		return false
	var capture := OS.get_environment("GSA_OTA_FINALE_BRIEF_REVIEW")
	for locale: String in ["en-US", "pt-BR"]:
		var words: Dictionary = fixture.locales[locale]
		var pt := locale == "pt-BR"
		if card.get_node("Heading").text != "HIST-11 · " + words.title \
				or card.get_node("Summary").text != words.summary \
				or not card.get_node("Status").text.contains("Não jogável" if pt else "Not playable") \
				or not card.get_node("Limit").text.contains("não inicia nem conclui" if pt else "does not start or complete"):
			_fail("The original language or read-only finale note changed")
			return false
		await process_frame
		for node: Control in card.get_children():
			if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
				_fail("Clipped finale reference in " + locale + ": " + str(node.name))
				return false
		for button: BaseButton in card.find_children("*", "BaseButton"):
			if button.name not in ["Back", "FinalePad", "FinaleOffice", "FinalePointView", "Language", "FinaleFieldCues"] \
					or not root.get_visible_rect().grow(-12).encloses(button.get_global_rect()):
				_fail("Unapproved finale control or clipped button: " + str(button.name))
				return false
		if not capture.is_empty():
			if DisplayServer.get_name() == "headless":
				_fail("The original finale screenshot needs a renderer")
				return false
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(capture.path_join("finale-brief-" + ("pt" if pt else "en") + ".png")) != OK:
				_fail("Could not write the original finale briefing image")
				return false
		await _tap(KEY_ENTER)
	for i in 8:
		if card.get_node("Back").has_focus():
			print("GSA_OTA_HIST11_ORIGINAL_LOCAL_BRIEF_PASS 2")
			return true
		await _tap(KEY_TAB)
	_fail("Finale briefing navigation did not return to Back")
	return false


func _verify_finale_briefing(close: Key) -> bool:
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	for name: String in ["BusBriefing", "TunnelBriefing", "RainBriefing", "SerraPractice", "WorksPractice", "FinaleBriefing"]:
		await _tap(KEY_TAB)
		var focused := root.gui_get_focus_owner()
		if focused == null or focused.name != name:
			_fail("Unexpected regional reference tab stop: " + name)
			return false
	await _tap(KEY_ENTER)
	if not await _wait_for(FINALE_BRIEFING):
		_fail("The Great Survey briefing did not open")
		return false
	var card := current_scene.get_node("Center/Content")
	if not card.get_node("Back").has_focus() or not card.get_node("Status").text.contains("Not playable"):
		_fail("The Great Survey must appear as read-only, with Back focused")
		return false
	var requirements := {
		"Objective": ["City Hall", "Elias", "Arnaldo", "contracted roads"],
		"Acquisition": ["Old Center, Port, Waterfront and Serra", "sector-tagged upload", "both cloud and pavement-profile approval"],
		"Coverage": ["90% of useful 2 m grid cells", "20 distinct returns per m²", "also average 20 returns per m²"],
		"Vertical": ["two independent road patches", "0.050 m plane RMSE"],
		"Limit": ["Upload any pending returns", "approved Office delivery", "does not start or complete the finale or grant rewards"],
	}
	for name: String in requirements:
		for phrase: String in requirements[name]:
			if not card.get_node(name).text.contains(phrase):
				_fail("Missing original finale requirement: " + phrase)
				return false
	if not await _check_original_finale_locales(card):
		return false
	if "--finale-locale-only" in OS.get_cmdline_user_args():
		await _tap(close)
		if not await _wait_for(REGIONAL) or not current_scene.get_node("Center/Content/Back").has_focus() \
				or files != DirAccess.get_files_at("user://") or directories != DirAccess.get_directories_at("user://"):
			_fail("The read-only finale locale switch changed state, files or Back focus")
			return false
		return true
	await _tap(KEY_TAB)
	if not card.get_node("Practice/FinalePad").has_focus():
		_fail("The upload radius practice is not keyboard accessible")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for(FINALE_PAD):
		_fail("The original upload radius practice did not open")
		return false
	var practice := current_scene.get_node("Center/Content")
	if not practice.get_node("Back").has_focus() or not FinalePad.within_pad(3.0, 0.0, 4.0) \
			or not FinalePad.within_pad(0.0, 0.0, 5.0) or FinalePad.within_pad(3.0, 0.0, 4.001) \
			or FinalePad.within_pad(-9.0, 0.0, 0.0) or FinalePad.within_pad(INF, 0.0, 0.0):
		_fail("Shared original upload geometry changed")
		return false
	for item: Array in [["AtLimit", "5.00000", "Within"], ["Beyond", "5.00080", "Outside"]]:
		await _tap(KEY_TAB)
		if not practice.get_node("Examples/" + item[0]).has_focus():
			_fail("Unexpected field pad tab stop")
			return false
		await _tap(KEY_ENTER)
		await process_frame
		if not practice.get_node("Distance").text.contains(item[1]) or not practice.get_node("Result").text.begins_with(item[2]):
			_fail("The horizontal and vertical offsets did not produce the original verdict")
			return false
		for node: Control in practice.get_children():
			if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
				_fail("Clipped Great Survey pad practice")
				return false
	for item: Array in [["OtherPad", "Port pad center", "Wrong sector"], ["MatchingPad", "Old Center pad center", "Matching pad"]]:
		await _tap(KEY_TAB)
		if not practice.get_node("Sectors/" + item[0]).has_focus():
			_fail("The matching-pad practice is not keyboard accessible")
			return false
		await _tap(KEY_ENTER)
		await process_frame
		var same_input: bool = practice.get_node("Distance").text.begins_with("12 pending Old Center returns.")
		if not same_input or not practice.get_node("Distance").text.contains(item[1]) \
				or not practice.get_node("Result").text.begins_with(item[2]):
			_fail("Changing only the pad must not relabel the prepared scan batch")
			return false
		for node: Control in practice.get_children():
			if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
				_fail("Clipped matching-pad practice")
				return false
	if FinalePad.pad_matches_pending(&"", FinalePad.OLD_CENTER) \
			or FinalePad.pad_matches_pending(FinalePad.OLD_CENTER, &""):
		_fail("An empty pending sector or absent pad cannot qualify")
		return false
	if DisplayServer.get_name() != "headless":
		var capture := OS.get_environment("GSA_OTA_FINALE_PAD_REVIEW")
		if not capture.is_empty():
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(capture.path_join("finale-pad-practice.png")) != OK:
				_fail("Missing Great Survey pad review image")
				return false
	await _tap(KEY_ESCAPE)
	if not await _wait_for(FINALE_BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Upload pad practice did not restore the original briefing")
		return false
	for button: String in ["FinalePad", "FinaleOffice"]:
		await _tap(KEY_TAB)
		var focus := root.gui_get_focus_owner()
		if focus == null or focus.name != button:
			_fail("Unexpected Great Survey practice focus")
			return false
	await _tap(KEY_ENTER)
	if not await _wait_for("res://campaign/hist_11_office_practice.tscn"):
		_fail("Great Survey Office practice did not open")
		return false
	var office := current_scene.get_node("Center/Content")
	if not office.get_node("Back").has_focus():
		_fail("Office practice did not focus Back")
		return false
	for expected: Array in [["Duplicate", "3/4 sectors uploaded", "3/4 passed", "Serra: no protected upload"],
			["Pavement", "4/4 sectors uploaded", "3/4 passed", "Serra: cloud passed, pavement profile did not"],
			["AllPass", "4/4 sectors uploaded", "4/4 passed", "Serra: both passed"]]:
		await _tap(KEY_TAB)
		var focus := root.gui_get_focus_owner()
		if focus == null or focus.name != expected[0]:
			_fail("Unexpected Office example focus")
			return false
		await _tap(KEY_ENTER)
		var counts: String = office.get_node("Counts").text
		if not counts.contains(expected[1]) or not counts.contains(expected[2]) \
				or not office.get_node("Rows").text.contains(expected[3]):
			_fail("Prepared Office evidence gave the wrong verdict")
			return false
		for node: Control in office.get_children():
			if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
				_fail("Clipped finale Office practice")
				return false
	await _tap(KEY_TAB)
	if not office.get_node("Examples/Pending").has_focus():
		_fail("The pending-returns example is not reachable from the Office keyboard route")
		return false
	await _tap(KEY_ENTER)
	if not office.get_node("Counts").text.contains("Four protected sector uploads") \
			or not office.get_node("Counts").text.contains("12 new Old Center returns") \
			or not office.get_node("Rows").text.contains("review have not started") \
			or not office.get_node("Outcome").text.contains("matching Old Center pad"):
		_fail("A pending van buffer incorrectly entered the prepared review")
		return false
	for node: Control in office.get_children():
		if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
			_fail("Clipped pending-returns example")
			return false
	if DisplayServer.get_name() != "headless":
		var capture := OS.get_environment("GSA_OTA_FINALE_PENDING_REVIEW")
		if not capture.is_empty():
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(capture.path_join("finale-pending-office.png")) != OK:
				_fail("Missing pending-returns review capture")
				return false
	print("GSA_OTA_HIST11_PENDING_DELIVERY_PRACTICE_PASS")
	await _tap(KEY_TAB)
	if not office.get_node("GridPractice").has_focus():
		_fail("Cloud grid drill is not reachable from the Office keyboard route")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for("res://campaign/hist_11_grid_practice.tscn"):
		_fail("Office cloud grid did not open")
		return false
	var grid := current_scene.get_node("Center/Content")
	var grid_idle = current_scene.get_node_or_null("StaticReadingIdle")
	if grid_idle == null or grid_idle.get_script() != preload("res://campaign/static_reading_panel.gd") or grid_idle._owns:
		_fail("Prepared cloud grid did not scope idle rendering to the native page.")
		return false
	if not grid.get_node("Back").has_focus():
		_fail("Cloud grid did not focus Back")
		return false
	for witness: Array in [["Missing", "57/64", "fail", "20.00000", "pass"],
			["Thin", "58/64", "pass", "19.99375", "fail"]]:
		await _tap(KEY_TAB)
		var focus := root.gui_get_focus_owner()
		if focus == null or focus.name != witness[0]:
			_fail("Unexpected cloud-grid example focus")
			return false
		await _tap(KEY_ENTER)
		var coverage: String = grid.get_node("Coverage").text
		var density: String = grid.get_node("Density").text
		if not coverage.contains(witness[1]) or not coverage.contains("(" + witness[2]) \
				or not density.contains(witness[3]) or not density.contains("(" + witness[4]):
			_fail("Coverage and density were conflated in the cloud-grid drill")
			return false
		for node: Control in grid.get_children():
			if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
				_fail("Clipped cloud-grid practice")
				return false
		if DisplayServer.get_name() != "headless":
			var capture := OS.get_environment("GSA_OTA_FINALE_GRID_REVIEW")
			if not capture.is_empty():
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(capture.path_join("%s.png" % witness[0])) != OK:
					_fail("Cloud-grid practice screenshot failed")
					return false
	var prior_idle := OS.low_processor_usage_mode
	var prior_sleep := OS.low_processor_usage_mode_sleep_usec
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = 9137
	grid_idle._enable_if_available()
	var owned: bool = grid_idle._owns and OS.low_processor_usage_mode
	await _tap(KEY_ESCAPE)
	var returned := await _wait_for("res://campaign/hist_11_office_practice.tscn")
	var restored := not OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec == 9137
	OS.low_processor_usage_mode = prior_idle
	OS.low_processor_usage_mode_sleep_usec = prior_sleep
	if not returned or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Cloud-grid practice did not restore Office focus")
		return false
	if not owned or not restored:
		_fail("Cloud grid idle settings leaked past the keyboard exit.")
		return false
	print("GSA_OTA_HIST11_CLOUD_GRID_IDLE_LIFECYCLE_PASS")
	office = current_scene.get_node("Center/Content")
	for target: String in ["Duplicate", "Pavement", "AllPass", "Pending", "GridPractice", "PlanePractice"]:
		await _tap(KEY_TAB)
		var focused := root.gui_get_focus_owner()
		if focused == null or focused.name != target:
			_fail("The independent road-check drill is not on the Office keyboard route")
			return false
	await _tap(KEY_ENTER)
	if not await _wait_for("res://campaign/hist_11_plane_practice.tscn"):
		_fail("Independent road-check practice did not open")
		return false
	var planes := current_scene.get_node("Center/Content")
	if not planes.get_node("Back").has_focus():
		_fail("Road-check practice did not focus Back")
		return false
	for example: Array in [["Missing", "0.04999 m · pass", "RMSE unavailable", "outside the box"],
			["Limit", "0.05000 m · pass", "0.05002 m · fail", "exceeds the limit"]]:
		await _tap(KEY_TAB)
		if not planes.get_node("Examples/" + example[0]).has_focus():
			_fail("Road-check cases are not keyboard accessible")
			return false
		await _tap(KEY_ENTER)
		if not planes.get_node("West").text.contains(example[1]) or not planes.get_node("East").text.contains(example[2]) \
				or not planes.get_node("Outcome").text.contains(example[3]):
			_fail("Independent road checks did not distinguish the two recollection reasons")
			return false
		for node: Control in planes.get_children():
			if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
				_fail("Clipped road-check practice")
				return false
		if DisplayServer.get_name() != "headless":
			var capture := OS.get_environment("GSA_OTA_FINALE_PLANE_REVIEW")
			if not capture.is_empty():
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(capture.path_join("%s.png" % example[0])) != OK:
					_fail("Road-check practice screenshot failed")
					return false
	await _tap(KEY_ESCAPE)
	if not await _wait_for("res://campaign/hist_11_office_practice.tscn") or \
			not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Road-check practice did not restore Office focus")
		return false
	for target: String in ["Duplicate", "Pavement", "AllPass", "Pending", "GridPractice", "PlanePractice", "PavementPractice"]:
		await _tap(KEY_TAB)
		if root.gui_get_focus_owner() == null or root.gui_get_focus_owner().name != target:
			_fail("Pavement strip practice is not keyboard accessible")
			return false
	await _tap(KEY_ENTER)
	if not await _wait_for("res://campaign/hist_11_pavement_practice.tscn"):
		_fail("Pavement strip practice did not open")
		return false
	var strip := current_scene.get_node("Center/Content")
	if not strip.get_node("Back").has_focus():
		_fail("Pavement strip practice did not focus Back")
		return false
	var results := {}
	for example: Array in [["Centre", "61/64", "Pavement passes", false], ["Wide", "60/64", "Pavement fails", true]]:
		await _tap(KEY_TAB)
		if not strip.get_node("Examples/" + example[0]).has_focus():
			_fail("Pavement cases are not keyboard accessible")
			return false
		await _tap(KEY_ENTER)
		var verdict: String = strip.get_node("Verdict").text
		if not verdict.contains("1024 returns") or not verdict.contains(example[1]) or not verdict.contains(example[2]) \
				or strip.get_node("Recollect").text.contains("55–56 m") != example[3]:
			_fail("Pavement exercise conflated total returns with centre-strip support")
			return false
		results[example[0]] = [verdict, strip.get_node("Recollect").text, strip.get_node("Outcome").text]
		for node: Control in strip.get_children():
			if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
				_fail("Clipped pavement strip practice")
				return false
		if DisplayServer.get_name() != "headless":
			var capture := OS.get_environment("GSA_OTA_FINALE_PAVEMENT_REVIEW")
			if not capture.is_empty():
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(capture.path_join("%s.png" % example[0])) != OK:
					_fail("Pavement strip screenshot failed")
					return false
	for example: String in ["Centre", "Wide"]:
		await _tap(KEY_TAB, example == "Centre")
		if not strip.get_node("Examples/" + example).has_focus():
			_fail("Unable to revisit the pavement examples by keyboard")
			return false
		await _tap(KEY_ENTER)
		var lines := [strip.get_node("Verdict").text, strip.get_node("Recollect").text, strip.get_node("Outcome").text]
		if lines != results[example]:
			_fail("Revisiting a prepared example changed its result")
			return false
		if DisplayServer.get_name() != "headless":
			var revisit := OS.get_environment("GSA_OTA_FINALE_PAVEMENT_REVIEW")
			if not revisit.is_empty():
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(revisit.path_join("%s-repeat.png" % example)) != OK:
					_fail("Pavement practice revisit screenshot failed")
					return false
	await _tap(KEY_ESCAPE)
	if not await _wait_for("res://campaign/hist_11_office_practice.tscn") or \
			not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Pavement strip practice did not restore Office focus")
		return false
	await _tap(KEY_ESCAPE)
	if not await _wait_for(FINALE_BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("Office practice did not restore the briefing")
		return false
	await _tap(close)
	if not await _wait_for(REGIONAL) or not current_scene.get_node("Center/Content/Back").has_focus():
		_fail("The Great Survey reference did not restore regional Back focus")
		return false
	if files != DirAccess.get_files_at("user://") or directories != DirAccess.get_directories_at("user://"):
		_fail("The Great Survey reference changed save files")
		return false
	print("GSA_OTA_HIST11_REFERENCE_BRIEF_PASS")
	print("GSA_OTA_HIST11_PAD_PRACTICE_PASS")
	print("GSA_OTA_HIST11_MATCHING_PAD_PRACTICE_PASS")
	print("GSA_OTA_HIST11_OFFICE_PRACTICE_PASS")
	print("GSA_OTA_HIST11_CLOUD_GRID_PRACTICE_PASS")
	print("GSA_OTA_HIST11_CLOUD_PLANES_PRACTICE_PASS")
	print("GSA_OTA_HIST11_PAVEMENT_PRACTICE_PASS")
	return true


func _verify_serra_practice(close: Key) -> bool:
	var before_files := DirAccess.get_files_at("user://")
	var before_dirs := DirAccess.get_directories_at("user://")
	for stop in 4:
		await _tap(KEY_TAB)
	if root.gui_get_focus_owner() == null or root.gui_get_focus_owner().name != "SerraPractice":
		_fail("Optional Serra practice must follow the original rainy-night briefing")
		return false
	await _tap(KEY_ENTER)
	if not await _wait_for("res://campaign/hist_09_serra_practice.tscn"):
		_fail("Serra practice did not open")
		return false
	var fields := current_scene.get_node("Center/Content")
	if fields.get_node("Heading").text != "Grilleiros in the Rearview" \
			or fields.get_node("Subtitle").text != "HIST-09 · Serra Boundary Survey" \
			or not fields.get_node("Actions/Agree").has_focus() or not fields.get_node("Status").text.contains("Mestre Bastos") \
			or not fields.get_node("Briefing").text.contains("City Hall"):
		_fail("Missing Serra briefing or the initial practice button")
		return false
	await _tap(KEY_ENTER)
	var first: String = fields.get_node("Review").text
	await _tap(KEY_TAB)
	if not fields.get_node("Actions/Recheck").has_focus():
		_fail("Missing next keyboard stop for the weak repeat")
		return false
	await _tap(KEY_ENTER)
	var second: String = fields.get_node("Review").text
	if not first.contains("0.04 m  ·  Horizontal offset: 2.00 m") or not first.contains("Confirmed") \
			or not second.contains("0.10 m  ·  Horizontal offset: 2.00 m") or not second.contains("Repeat check failed"):
		_fail("Practice must demonstrate different repeat outcomes for the same horizontal offset")
		return false
	await _tap(KEY_TAB)
	if not fields.get_node("Actions/Shot").has_focus():
		_fail("Missing keyboard route to one Serra station reading")
		return false
	await _tap(KEY_ENTER)
	var shot: String = fields.get_node("Review").text
	if not shot.contains("azimuth zero points east") or not shot.contains("1.45 m instrument height") \
			or not shot.contains("(106.00, 200.00, 51.45)") or not shot.contains("cannot confirm movement"):
		_fail("Serra practice must preserve the distinct raw reading and the original ENU convention")
		return false
	var capture := OS.get_environment("GSA_OTA_SERRA_PRACTICE_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(capture) != OK:
			_fail("Could not capture Serra practice")
			return false
	for node: Control in fields.get_children():
		if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
			_fail("Serra practice clipped: " + str(node.name))
			return false
	await _tap(KEY_TAB)
	if not fields.get_node("Actions/Back").has_focus():
		_fail("No keyboard route back from the Serra outcomes")
		return false
	await _tap(KEY_TAB)
	if not fields.get_node("Reference/Next").has_focus():
		_fail("Missing keyboard route to the original fictional layout")
		return false
	for mark in 6:
		await _tap(KEY_ENTER)
		var row: String = fields.get_node("Review").text
		if not row.contains("Original mark %02d" % (mark + 1)) or not row.contains("A ground:") \
				or not row.contains("B ground:") or not row.contains("Add 1.45 m") \
				or (mark == 0 and not row.contains("501345 / 7401655 / 128.700")):
			_fail("Original mark or reference coordinates are missing")
			return false
	await _tap(KEY_ENTER)
	var pads: String = fields.get_node("Review").text
	if not pads.contains("501305 / 7401608 / 125.564") or not pads.contains("501810 / 7401608 / 139.704") \
			or not pads.contains("not observations"):
		_fail("Upload pads must remain separate from observations")
		return false
	await _tap(KEY_ENTER)
	if not fields.get_node("Review").text.contains("Original mark 01"):
		_fail("Original layout did not loop to the first mark")
		return false
	for node: Control in fields.get_children():
		if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
			_fail("Original layout clipped: " + str(node.name))
			return false
	var layout_capture := OS.get_environment("GSA_OTA_SERRA_LAYOUT_CAPTURE")
	if not layout_capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(layout_capture) != OK:
			_fail("Could not capture original Serra layout")
			return false
	await _tap(KEY_TAB)
	if not fields.get_node("Reference/Office").has_focus():
		_fail("Raw-to-Office practice must be keyboard reachable")
		return false
	var witnesses := [["0.04 m · Horizontal offset: 2.00 m", "displacement confirmed"],
		["0.10 m · Horizontal offset: 2.00 m", "Reoccupy"], ["1.40 m", "below 1.50 m"],
		["Station B is missing", "cannot confirm movement"]]
	for i in witnesses.size():
		await _tap(KEY_ENTER)
		var review: String = fields.get_node("Review").text
		if not review.contains(witnesses[i][0]) or not review.contains(witnesses[i][1]) \
				or not review.contains("501345 / 7401655 / 128.700"):
			_fail("Raw-to-Office witness or immutable reference changed")
			return false
		for node: Control in fields.get_children():
			if not root.get_visible_rect().grow(-12).encloses(node.get_global_rect()):
				_fail("Raw-to-Office result clipped: " + str(node.name))
				return false
		var raw_capture := OS.get_environment("GSA_OTA_SERRA_RAW_OFFICE_CAPTURE")
		if i == 0 and not raw_capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(raw_capture) != OK:
				_fail("Could not capture the raw-to-Office result")
				return false
	await _tap(KEY_TAB, true)
	await _tap(KEY_TAB, true)
	if not fields.get_node("Actions/Back").has_focus():
		_fail("Keyboard must return to Back from the reference button")
		return false
	print("GSA_OTA_HIST09_ORIGINAL_LAYOUT_PRACTICE_PASS")
	print("GSA_OTA_HIST09_RAW_OFFICE_PRACTICE_PASS")
	await _tap(close)
	if not await _wait_for(REGIONAL) or not current_scene.get_node("Center/Content/Back").has_focus() \
			or before_files != DirAccess.get_files_at("user://") or before_dirs != DirAccess.get_directories_at("user://"):
		_fail("Serra practice must return to regional notes without writing save files")
		return false
	print("GSA_OTA_HIST09_STORY_TITLE_PASS")
	print("GSA_OTA_HIST09_SERRA_PRACTICE_PASS")
	print("GSA_OTA_HIST09_STATION_PRACTICE_PASS")
	return true


func _unrevealed_lesson(content: Control) -> bool:
	return content.get_node("Actions/Fit").has_focus() and content.get_node("Actions/Check").disabled \
		and content.get_node("CheckNote").text.contains("hidden") \
		and not content.get_node("CheckNote").text.contains("500120")


func _verify_control_lesson() -> bool:
	var content := current_scene.get_node("Center/Content") as Control
	await process_frame
	for item: Control in content.get_children():
		if not root.get_visible_rect().encloses(item.get_global_rect()):
			return false
	if not _unrevealed_lesson(content) or not _history_note_fits(content):
		return false
	current_scene._reveal_check()
	if not _unrevealed_lesson(content):
		return false
	var refs := [500010.0, 500230.0]
	var reads := [500009.20, 500228.80]
	var shift := Lesson.fit_east_m(refs, reads)
	if not is_equal_approx(shift, 1.0) \
			or not is_equal_approx(Lesson.fit_east_m(refs, [500009.70, 500228.80]), 0.75):
		return false
	var below := Lesson.check_residual_m(shift, 500118.65, 500120.0)
	var above := Lesson.check_residual_m(shift, 500118.65, 500119.30)
	if not is_equal_approx(below, -0.35) or not is_equal_approx(above, 0.35) \
			or Lesson.fit_east_m(refs, reads) != shift:
		return false
	await _tap(KEY_ENTER)
	if not content.get_node("Actions/Check").has_focus() or content.get_node("Actions/Check").disabled \
			or not content.get_node("FitNote").text.contains("+1.00 m") \
			or not content.get_node("CheckNote").text.contains("hidden"):
		return false
	await _tap(KEY_ENTER)
	var check_text: String = content.get_node("CheckNote").text
	if not _history_note_fits(content):
		return false
	print("GSA_OTA_OLD_CENTER_FIELD_NOTE_PASS")
	return content.get_node("Actions/Back").has_focus() and check_text.contains("500119.65 m") \
		and check_text.contains("500120.00 m") and check_text.contains("-0.35 m") \
		and check_text.contains("west of the reference") and content.get_node("FitNote").text.contains("+1.00 m")


func _history_note_fits(content: Control) -> bool:
	var note: Label = content.get_node("HistoryNote")
	var actions: Control = content.get_node("Actions")
	return note.is_visible_in_tree() and note.focus_mode == Control.FOCUS_NONE \
		and root.get_visible_rect().encloses(note.get_global_rect()) \
		and root.get_visible_rect().encloses(actions.get_global_rect()) \
		and actions.get_global_rect().end.y <= root.get_visible_rect().end.y - 12.0 \
		and not note.get_global_rect().intersects(actions.get_global_rect()) \
		and note.text.contains("Zero Stone of São Datum") \
		and note.text.contains("Old Commerce Clock Bench") \
		and note.text.contains("not used here")


func _open(path: String) -> bool:
	return change_scene_to_file(path) == OK and await _wait_for(path)


func _wait_for(path: String) -> bool:
	for tick in range(15):
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _tap(key: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.shift_pressed = shift
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	var released := event.duplicate() as InputEventKey
	released.pressed = false
	Input.parse_input_event(released)
	await process_frame


func _fail(message: String) -> void:
	printerr("Story briefing smoke: " + message)
	quit(1)
