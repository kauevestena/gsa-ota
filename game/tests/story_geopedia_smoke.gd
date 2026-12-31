extends SceneTree

const NewsCatalog = preload("res://campaign/sao_datum_news.json")
const MarksCatalog = preload("res://campaign/historical_geodesy_reference.json")
const MentorCatalog = preload("res://campaign/campaign_mentor_voices.json")
const TimingCatalog = preload("res://campaign/geopedia_time_sync.json")
const HelenaCatalog = preload("res://campaign/geodesy_fm_original.json")
const DmiCatalog = preload("res://campaign/geopedia_dmi_zupt.json")
const ImuCatalog = preload("res://campaign/geopedia_imu_ins.json")
const RmseCatalog = preload("res://campaign/geopedia_rmse.json")
const RackCatalog = preload("res://campaign/mount_revision_reference.json")
const Hist03Voices = preload("res://campaign/hist03_original_voices.json")
const Hist03Briefing = preload("res://campaign/hist03_original_briefing.json")
const OrlaCatalog = preload("res://campaign/orla_tropica_radio.json")
const PortForemanCatalog = preload("res://campaign/port_foreman_cue.json")

const STORY := "res://campaign/story_briefing.tscn"
const SCREEN := "res://campaign/story_geopedia.tscn"
var _lidar_material_only := "--lidar-material-only" in OS.get_cmdline_user_args()
var _entry_rig_only := "--entry-rig-only" in OS.get_cmdline_user_args()
var _preview_only := "--preview-only" in OS.get_cmdline_user_args()
var _drainage_brief_only := "--drainage-brief-only" in OS.get_cmdline_user_args()
var _navigation_only := "--navigation-only" in OS.get_cmdline_user_args()
var _boresight_only := "--boresight-only" in OS.get_cmdline_user_args()
var _sidewalk_summary_only := "--sidewalk-summary-only" in OS.get_cmdline_user_args()
var _imu_archive_only := "--imu-archive-only" in OS.get_cmdline_user_args()
var _rmse_archive_only := "--rmse-archive-only" in OS.get_cmdline_user_args()
var _mentor_response_only := "--mentor-response-only" in OS.get_cmdline_user_args()
var _city_clean_only := "--city-clean-only" in OS.get_cmdline_user_args()
var _city_lens_only := "--city-lens-only" in OS.get_cmdline_user_args()
var _selected_privacy_only := "--selected-privacy-only" in OS.get_cmdline_user_args()


func _check_activity_archive(panel: Node, is_field: bool, files: PackedStringArray, dirs: PackedStringArray) -> bool:
	var receipt: Dictionary = preload("res://campaign/original_field_dispatch.json").data if is_field 		else preload("res://campaign/original_workshop_cues.json").data
	var heading := "Geopédia · %d/27" % (25 if is_field else 24)
	var ids := ["act_timetrial_dispatch", "act_landmark_occupy"] if is_field 		else ["act_workshop_arcade_assist", "act_workshop_technical_tune"]
	var speakers := ["radio_dispatch", "dona_clara"] if is_field else ["eng_arnaldo", "eng_arnaldo"]
	if receipt.cues.size() != 2:
		_fail("An activity archive lost one of its original prompts")
		return false
	for i in 2:
		if receipt.cues[i].id != ids[i] or receipt.cues[i].speaker_id != speakers[i]:
			_fail("An activity archive changed its source identity")
			return false
	for locale: String in ["en-US", "pt-BR"]:
		var pt := locale == "pt-BR"
		var title := ("Orientações originais das atividades de campo" if pt else "Original field activity dispatch") 			if is_field else ("Engenheiro Arnaldo · Diálogo original na oficina" if pt else "Engineer Arnaldo · Original workshop dialogue")
		var first: String = receipt.cues[0].text[locale]
		var second: String = receipt.cues[1].text[locale]
		if is_field:
			first = ("Rádio Despacho: " if pt else "Radio Dispatch: ") + first
			second = "Dona Clara: " + second
		if not await _check(panel, title, first, second, "", "", false):
			return false
		var note := panel.get_node("Note") as Label
		var term := ("fixação RTK" if pt else "RTK fix timer") if is_field else ("calibração" if pt else "calibration")
		if panel.get_node("Heading").text != heading or not note.text.contains(term) 				or not root.get_visible_rect().encloses(note.get_global_rect()) 				or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible 				or panel.get_node("RelatedArticle").visible or files != DirAccess.get_files_at("user://") 				or dirs != DirAccess.get_directories_at("user://"):
			_fail("An activity archive exposed controls, changed files, or did not fit the view")
			return false
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	return true


func _check_boresight(panel: Node, files: PackedStringArray, dirs: PackedStringArray) -> bool:
	var catalog: Dictionary = preload("res://campaign/geopedia_boresight.json").data
	var demo: Dictionary = catalog.teaching_example
	if catalog.id != "geopedia.boresight" or catalog.scope != "original_reference_not_mission_gate" \
			or demo.scope != "synthetic_normal_coverage_only_not_calibration" \
			or absf(sin(float(demo.rotation_rad)) * float(demo.target_range_m) - float(demo.lateral_offset_m)) > 0.0000001 \
			or demo.normal_sets.size() != 2:
		return _fail("Missing the original boresight archive and its separate worked example")
	for row: Dictionary in demo.normal_sets:
		var normals: Array = row.normals_enu
		var axes := Basis(Vector3(normals[0][0], normals[0][1], normals[0][2]),
			Vector3(normals[1][0], normals[1][1], normals[1][2]),
			Vector3(normals[2][0], normals[2][1], normals[2][2]))
		var det := axes.determinant()
		if absf(det * det / 27.0 - float(row.expected_determinant)) > 0.0000001:
			return _fail("The normals no longer match the source rank witness")
	var article: Dictionary = catalog.article
	for locale: String in ["en-US", "pt-BR"]:
		var pt := locale == "pt-BR"
		if not await _check(panel, article.title[locale], article.example[locale], article.unit_effect[locale],
				article.model_limit[locale], "", false):
			return false
		var note := panel.get_node("Note") as Label
		if not note.text.contains("componente vertical" if pt else "vertical component") \
				or not root.get_visible_rect().grow(-8).encloses(note.get_global_rect()) \
				or panel.get_node("Heading").text != "Geopédia · 27/27" \
				or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible \
				or panel.get_node("RelatedArticle").visible or files != DirAccess.get_files_at("user://") \
				or dirs != DirAccess.get_directories_at("user://"):
			return _fail("Boresight layout or read-only boundaries changed")
		var capture := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
		if _boresight_only and not capture.is_empty():
			if DisplayServer.get_name() == "headless":
				return _fail("Native boresight screenshots need a renderer")
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(capture.path_join("boresight-" + ("pt" if pt else "en") + ".png")) != OK:
				return _fail("Could not capture the boresight article")
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	print("GSA_OTA_GEOPEDIA_BORESIGHT_ARCHIVE_PASS 2 2")
	return true


func _check_lidar_preview(panel: Node, files: PackedStringArray, dirs: PackedStringArray) -> bool:
	var receipt: Dictionary = preload("res://campaign/original_lidar_preview_diagnostic.json").data
	if receipt.scope != "original_city_display_preview_not_scientific_acquisition" \
			or int(receipt.display_capacity_points) != 18000 or receipt.profiles.size() != 3:
		_fail("Missing the original read-only technical tablet diagnostic")
		return false
	for pt: bool in [false, true]:
		var sep := "." if pt else ","
		var title := "LiDAR: o que a prévia da cidade conta" if pt else "LiDAR: what the city preview counts"
		var example := "Kombi L4: 1%s000 / 1%s000\nPickup L5: 8%s000 / 4%s000\nVan L6: 16%s000 / 4%s000" % [sep, sep, sep, sep, sep, sep]
		var cap := "18%s000" % sep
		var separation := "não a aquisição" if pt else "not acquisition"
		if not await _check(panel, title, example, cap, separation, "", false):
			return false
		var note := panel.get_node("Note") as Label
		if panel.get_node("Heading").text != "Geopédia · 26/27" or not note.text.contains("FPS") \
				or not note.text.contains("8 de 32" if pt else "8 of 32") \
				or not root.get_visible_rect().grow(-8).encloses(note.get_global_rect()) \
				or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible \
				or panel.get_node("RelatedArticle").visible or files != DirAccess.get_files_at("user://") \
				or dirs != DirAccess.get_directories_at("user://"):
			_fail("The read-only preview diagnostic has exposed controls, changed files, or clipped text")
			return false
		var capture := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
		if _preview_only and not capture.is_empty():
			if DisplayServer.get_name() == "headless":
				return _fail("Native archive screenshots need a renderer")
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(capture.path_join("lidar-preview-" + ("pt" if pt else "en") + ".png")) != OK:
				return _fail("Could not capture the preview diagnostic")
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	print("GSA_OTA_ORIGINAL_LIDAR_PREVIEW_PASS 2")
	return true


func _check_l4_fan(panel: Node, files: PackedStringArray, dirs: PackedStringArray) -> bool:
	if FileAccess.get_sha256("res://campaign/original_l4_facade_fan.json") != "0fa0111351a5c6b664822b994de3b80f808b7a2b1f0f5fdf310ebae671d3b59f":
		return _fail("D-14 fan fixture differs from pinned gsa-spec #272")
	var d: Dictionary = preload("res://campaign/original_l4_facade_fan.json").data
	var Fan = preload("res://science/original_l4_fan.gd")
	var rays: Array = Fan.pattern()
	if d.decision != "D-14" or rays.size() != d.profile.samples_per_line or Fan.LINES_PER_SECOND != d.profile.lines_per_s or Fan.RANGE_M != d.profile.range_m or Fan.RANGE_SIGMA_M != d.profile.range_sigma_m or not Fan.beam(-1).is_empty() or not Fan.beam(100).is_empty():
		return _fail("Canonical L4 profile changed")
	for i in rays.size():
		var row: Dictionary = rays[i]
		var a := (float(i)/99.0-0.5)*PI
		var expected := [cos(-0.15)*cos(a),cos(-0.15)*sin(a),sin(-0.15)]
		if absf(row.azimuth_rad-a)>1e-12 or row.elevation_rad != -0.15:
			return _fail("Canonical original L4 angles changed")
		for axis in 3:
			if absf(row.direction_lidar[axis]-expected[axis])>1e-12:
				return _fail("Canonical original L4 direction changed")
	for row: Dictionary in d.prepared_rays:
		for axis in 3:
			if absf(rays[int(row.sample_index)].direction_lidar[axis]-row.direction_lidar[axis])>1e-12:
				return _fail("D-14 fixture direction mismatch")
	var ground: Dictionary = d.sample_ground
	var g: PackedFloat64Array = rays[int(ground.sample_index)].direction_lidar
	var r := float(ground.sensor_height_m)/-g[2]
	if absf(r-ground.expected_range_m)>1e-12 or absf(r*g[0]-ground.expected_forward_m)>1e-12:
		return _fail("Original floor intersection changed")
	var wall: Dictionary = d.sample_facade
	var v: PackedFloat64Array = rays[int(wall.sample_index)].direction_lidar
	var w := float(wall.facade_y_m-wall.sensor_y_m)/v[1]
	if absf(w-wall.expected_range_m)>1e-12:
		return _fail("Original façade intersection changed")
	if not await _focus_by_keyboard("L4FanDiagnostic"):
		return false
	await _key(KEY_ENTER)
	for pt: bool in [false,true]:
		if not await _check(panel, "Leque Canônico do L4 Voltado às Fachadas" if pt else "Canonical L4 Façade-Facing Fan",
				"−90°", "+90°", "−0,15 rad" if pt else "−0.15 rad", "4,05 m" if pt else "4.05 m"):
			return false
		if not panel.get_node("Note").text.contains("D-14") or panel.get_node("Heading").text != "Geopédia · 26/27" \
				or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible or not panel.get_node("RelatedArticle").visible or panel.get_node("RelatedArticle").text != ("Ler armazenamento original da nuvem" if pt else "Read original cloud storage") \
				or panel.get_node("L4FanDiagnostic").text != ("Voltar à prévia LiDAR" if pt else "Return to LiDAR preview") \
				or not root.get_visible_rect().grow(-8).encloses(panel.get_node("L4FanDiagnostic").get_global_rect()) \
				or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			return _fail("L4 fan reference changed progress, controls or viewport")
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("L4FanDiagnostic"):
		return false
	await _key(KEY_ENTER)
	if panel.get_node("Card").text != "LiDAR: what the city preview counts":
		return _fail("Did not return to original preview")
	print("GSA_OTA_CANONICAL_L4_FACADE_FAN_PASS 100 6 2")
	return true


func _check_original_navigation_start(panel: Node, pt: bool, lines: PackedStringArray,
		dirs: PackedStringArray, capture: String) -> bool:
	var fixture: Dictionary = preload("res://campaign/original_navigation_initialization.json").data
	if fixture.scope != "original_city_navigation_initialization_not_shared_rtk_or_mission" 			or int(fixture.earlier_fix_age_limit_ms) != 1000 or fixture.cases.size() != 4:
		return _fail("Expected the exact original initialization example")
	var states := ["waiting_velocity", "waiting_heading", "running", "waiting_velocity"]
	for i in states.size():
		if fixture.cases[i].status != states[i]:
			return _fail("Unexpected initialization case")
	if not await _focus_by_keyboard("RelatedArticle"):
		return false
	await _key(KEY_ENTER)
	var title := "Navegação: início da estimativa original" if pt else "Navigation: starting the original city estimate"
	var span := "1,00 s" if pt else "1.00 s"
	var stale := "1,01 s" if pt else "1.01 s"
	var scope := "não obtém RTK fixo" if pt else "obtain an RTK fix"
	if not await _check(panel, title, span, "[3, 1, 0] m/s", stale, "", false):
		return false
	if not panel.get_node("Note").text.contains(scope) or panel.get_node("ForecastResult").visible \
			or not root.get_visible_rect().grow(-12).encloses(
			panel.get_node("RelatedArticle").get_global_rect()) or lines != DirAccess.get_files_at("user://") 			or dirs != DirAccess.get_directories_at("user://"):
		return _fail("Startup reading acted on save data or displayed a result")
	if _navigation_only and not capture.is_empty():
		if DisplayServer.get_name() == "headless":
			return _fail("Native initialization screenshot needs a renderer")
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(capture.path_join("navigation-start-" + ("pt" if pt else "en") + ".png")) != OK:
			return _fail("Could not save the original navigation startup example")
	await _key(KEY_ENTER)
	return await _check(panel, "Navegação: leitura do mapa original da cidade" if pt
		else "Navigation: reading the original city map", "10 Hz", "600")


func _check_original_navigation_map(panel: Node, files: PackedStringArray, dirs: PackedStringArray,
		start_pt: bool) -> bool:
	var result: Label = panel.get_node("ForecastResult")
	var drift: Dictionary = preload("res://campaign/geopedia_trajectory_drift.json").data.article
	if not await _focus_by_keyboard("Forecast"):
		return false
	await _key(KEY_ENTER)
	var map_source: Dictionary = preload("res://campaign/original_navigation_overlay.json").data
	if map_source.scope != "original_city_transient_navigation_display_not_product_or_mission":
		_fail("The new navigation page must remain diagnostic only")
		return false
	for pt: bool in [start_pt, not start_pt]:
		var title := "Navegação: leitura do mapa original da cidade" if pt else "Navigation: reading the original city map"
		var times := "5,1 a 65,0 s" if pt else "5.1 to 65.0 s"
		var hides := "não desliga os sensores" if pt else "does not stop the sensors"
		if not await _check(panel, title, "10 Hz", str(int(map_source.limits.capacity)), times, hides, false):
			return false
		var toggle := panel.get_node("Forecast") as Button
		if result.visible or not toggle.visible or not panel.get_node("Note").text.contains("±1σ") \
				or not root.get_visible_rect().grow(-12).encloses(toggle.get_global_rect()) \
				or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			_fail("Map reading changed save data or exposed a live result")
			return false
		var capture := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
		if _navigation_only and not capture.is_empty():
			if DisplayServer.get_name() == "headless":
				return _fail("Native navigation screenshots need a renderer")
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(capture.path_join("navigation-map-" + ("pt" if pt else "en") + ".png")) != OK:
				return _fail("Could not save the original navigation map reference")
		if not await _check_original_navigation_start(panel, pt, files, dirs, capture):
			return false
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Forecast"):
		return false
	await _key(KEY_ENTER)
	var locale := "pt-BR" if start_pt else "en-US"
	if not await _check(panel, drift.title[locale], drift.example[locale], drift.unit_effect[locale],
			drift.model_limit[locale], "", false):
		return false
	print("GSA_OTA_ORIGINAL_NAVIGATION_MAP_PASS 2")
	print("GSA_OTA_ORIGINAL_NAVIGATION_INITIALIZATION_PASS 4 2")

	return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if _lidar_material_only:
		args.remove_at(args.find("--lidar-material-only"))
	if _entry_rig_only:
		args.remove_at(args.find("--entry-rig-only"))
	if _preview_only:
		args.remove_at(args.find("--preview-only"))
	if _boresight_only:
		args.remove_at(args.find("--boresight-only"))
	if _sidewalk_summary_only:
		args.remove_at(args.find("--sidewalk-summary-only"))
	if _navigation_only:
		args.remove_at(args.find("--navigation-only"))
	if _drainage_brief_only:
		args.remove_at(args.find("--drainage-brief-only"))
	if _imu_archive_only:
		args.remove_at(args.find("--imu-archive-only"))
	if _rmse_archive_only:
		args.remove_at(args.find("--rmse-archive-only"))
	if _mentor_response_only:
		args.remove_at(args.find("--mentor-response-only"))
	if _city_clean_only:
		args.remove_at(args.find("--city-clean-only"))
	if _city_lens_only:
		args.remove_at(args.find("--city-lens-only"))
	if _selected_privacy_only:
		args.remove_at(args.find("--selected-privacy-only"))
	if args.size() != 1:
		_fail("Pass the unchanged shared HIST-01 image coverage fixture directory")
		return
	var inputs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("inputs.json")))
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("expected.json")))
	var witness: Dictionary = expected["area-passes-id-missing"]
	var cells := "%d/%d" % [witness.covered_cell_count, inputs.allowed_cell_ids.size()]
	var facades := "%d/%d" % [witness.observed_facade_count, inputs.required_facade_ids.size()]
	if not witness.coverage_passed or witness.all_facades_passed or witness.missing_facade_ids != ["facade_20"] \
			or not is_equal_approx(witness.coverage_fraction, 0.95):
		_fail("The prepared example must pass coverage but fail a separate facade gate")
		return
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not await _tabs_to("StoryBriefing", 3):
		return
	await _key(KEY_ENTER)
	if not await _scene(STORY) or not await _tabs_to("Geopedia", 6):
		return
	await _key(KEY_ENTER)
	if not await _scene(SCREEN):
		return
	var panel := current_scene.get_node("Center/Content")
	if not panel.get_node("Back").has_focus() or not await _check(panel, "São Datum Local Frame & Map Projections",
			"[0.0, 0.0, 12.5]", "[100.0, 200.0, 12.5]"):
		_fail("Missing local teaching offsets or Back focus")
		return
	# Bounded read-only route from Title and Story, in either package or source.
	if _city_clean_only:
		if not await _focus_by_keyboard("Next"):
			return
		for topic in 21:
			await _key(KEY_ENTER)
		var article:Dictionary=preload("res://campaign/geopedia_exposure.json").data.article
		for locale:String in ["en-US","pt-BR"]:
			var pt:=locale=="pt-BR"
			if not await _check(panel, article.title[locale], article.example[locale], article.unit_effect[locale], article.model_limit[locale], "", false):return
			if not await _focus_by_keyboard("RelatedArticle"):return
			await _key(KEY_ENTER)
			if not await _check(panel,"Obstrução da lente na cidade" if pt else "City camera lens obstruction","12%","20%","40%","65%",false):return
			if not await _focus_by_keyboard("CalmPolicyReference"):return
			await _key(KEY_ENTER)
			if not await _check(panel,"Limpeza persistente da lente" if pt else "Persistent lens cleaning","45%","0 s","28%","35%"):return
			var words:String=panel.get_node("Example").text+" "+panel.get_node("Explanation").text
			if not words.contains("16%") or not words.contains("0%") or not words.contains("pedido mantido" if pt else "request retained") or not root.get_visible_rect().grow(-8).encloses(panel.get_node("CalmPolicyReference").get_global_rect()):
				return _fail("Missing cleaning witness or control overflow")
			if not await _focus_by_keyboard("CalmPolicyReference"):return
			await _key(KEY_ENTER)
			if not await _check(panel,"Obstrução da lente na cidade" if pt else "City camera lens obstruction","12%","20%","40%","65%",false):return
			if not await _focus_by_keyboard("RelatedArticle"):return
			await _key(KEY_ENTER)
			if not await _check(panel,article.title[locale],article.example[locale],article.unit_effect[locale],article.model_limit[locale],"",false):return
			if not await _focus_by_keyboard("Language"):return
			await _key(KEY_ENTER)
		await _key(KEY_ESCAPE)
		if not await _scene(STORY) or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			return _fail("City cleaning reference changed saves")
		print("GSA_OTA_GEOPEDIA_CITY_CLEAN_PASS 2")
		quit()
		return
	if _city_lens_only:
		if not await _focus_by_keyboard("Next"):
			return
		for topic in 21:
			await _key(KEY_ENTER)
		var article: Dictionary = preload("res://campaign/geopedia_exposure.json").data.article
		for locale: String in ["en-US", "pt-BR"]:
			if not await _check(panel, article.title[locale], article.example[locale], article.unit_effect[locale], article.model_limit[locale], "", false):
				return
			if not await _focus_by_keyboard("RelatedArticle"):
				return
			await _key(KEY_ENTER)
			if not await _check(panel, "Obstrução da lente na cidade" if locale == "pt-BR" else "City camera lens obstruction", "12%", "20%", "40%", "65%"):
				return
			if not panel.get_node("Explanation").text.contains("20%") or not root.get_visible_rect().grow(-8).encloses(panel.get_node("RelatedArticle").get_global_rect()) or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
				return _fail("City lens reference changed files or viewport")
			if not await _focus_by_keyboard("RelatedArticle"):
				return
			await _key(KEY_ENTER)
			if not await _check(panel, article.title[locale], article.example[locale], article.unit_effect[locale], article.model_limit[locale], "", false):
				return
			if not await _focus_by_keyboard("Language"):
				return
			await _key(KEY_ENTER)
		await _key(KEY_ESCAPE)
		if not await _scene(STORY) or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			return _fail("City lens lesson changed saves after returning")
		print("GSA_OTA_GEOPEDIA_CITY_LENS_PASS 2")
		quit()
		return
	if _selected_privacy_only:
		if not await _focus_by_keyboard("Next"):
			return
		for topic in 20:
			await _key(KEY_ENTER)
		var article: Dictionary = preload("res://campaign/geopedia_privacy.json").data.article
		for locale: String in ["en-US", "pt-BR"]:
			if not await _check(panel, article.title[locale], article.example[locale],
					article.unit_effect[locale], article.model_limit[locale], "", false):
				return
			var note: Label = panel.get_node("Note")
			if not note.text.contains("20/26") or note.text.count("20/20") != 2 or not note.text.contains("0/26") \
					or not root.get_visible_rect().grow(-8).encloses(note.get_global_rect()):
				_fail("Selected privacy lesson is missing its examples or does not fit")
				return
			var capture := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
			if not capture.is_empty():
				if DisplayServer.get_name() == "headless":
					_fail("Native privacy screenshots need a renderer")
					return
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(capture.path_join("selected-privacy-" + locale + ".png")) != OK:
					_fail("Could not save the selected privacy reference")
					return
			if not await _focus_by_keyboard("Language"):
				return
			await _key(KEY_ENTER)
		await _key(KEY_ESCAPE)
		if not await _scene(STORY) or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			_fail("Selected privacy lesson changed a save")
			return
		print("GSA_OTA_SELECTED_PRIVACY_LESSON_PASS 2")
		quit()
		return
	if _lidar_material_only:
		if not await _focus_by_keyboard("Next"):
			return
		for topic in 3:
			await _key(KEY_ENTER)
		if not await _focus_by_keyboard("Forecast"):
			return
		await _key(KEY_ENTER)
		if not await _check_lidar_material(panel, files, dirs):
			return
		await _key(KEY_ESCAPE)
		if not await _scene(STORY) or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			_fail("LiDAR material reference changed save after returning")
			return
		quit()
		return
	if _entry_rig_only:
		if not await _focus_by_keyboard("Next"):
			return
		for topic in 4:
			await _key(KEY_ENTER)
		if not await _check_entry_rig(panel, files, dirs) or not await _check_rig_overlap(panel, files, dirs):
			return
		await _key(KEY_ESCAPE)
		if not await _scene(STORY) or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			_fail("Entry rig reference changed save after returning")
			return
		quit()
		return
	if _mentor_response_only:
		if not await _focus_by_keyboard("Next"):
			return
		for topic in 13:
			await _key(KEY_ENTER)
		if await _check_mentor_response_archive(panel, files, dirs, OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")):
			quit()
		return
	if _rmse_archive_only:
		if not await _focus_by_keyboard("Next"):
			return
		for topic in 7:
			await _key(KEY_ENTER)
		if await _check_rmse_archive(panel, files, dirs):
			quit()
		return
	if _imu_archive_only:
		if not await _focus_by_keyboard("Next"):
			return
		for topic in 9:
			await _key(KEY_ENTER)
		if await _check_imu_archive(panel, files, dirs):
			quit()
		return
	if _sidewalk_summary_only:
		if not await _focus_by_keyboard("Previous"):
			return
		for topic in 8:
			await _key(KEY_ENTER)
		if await _check_original_sidewalk_summary(panel, files, dirs):
			quit()
		return
	if _navigation_only:
		if not await _focus_by_keyboard("Next"):
			return
		for topic in 8:
			await _key(KEY_ENTER)
		if not await _focus_by_keyboard("RelatedArticle"):
			return
		await _key(KEY_ENTER)
		if await _check_original_navigation_map(panel, files, dirs, false):
			quit()
		return
	if _drainage_brief_only:
		if not await _focus_by_keyboard("Next"):
			return
		for topic in 5:
			await _key(KEY_ENTER)
		if not await _focus_by_keyboard("Forecast"):
			return
		await _key(KEY_ENTER)
		if await _check_hist02_briefing(panel):
			quit()
		return
	# The last archives are reachable through ordinary keyboard wrapping.
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	if not await _check_boresight(panel, files, dirs):
		return
	if _boresight_only:
		quit()
		return
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	if not await _check_lidar_preview(panel, files, dirs) or not await _check_l4_fan(panel, files, dirs):
		return
	if _preview_only:
		quit()
		return
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	for is_field: bool in [true, false]:
		if not await _check_activity_archive(panel, is_field, files, dirs):
			return
		if not await _focus_by_keyboard("Previous"):
			return
		await _key(KEY_ENTER)
	print("GSA_OTA_ORIGINAL_ACTIVITY_ARCHIVES_PASS 4")
	var lever: Dictionary = preload("res://campaign/geopedia_lever_arm.json").data
	var track: Dictionary = preload("res://campaign/original_test_track_cue.json").data
	var demo_arm: Dictionary = lever.teaching_example
	if lever.id != "geopedia.lever_arm" or track.cue.speaker_id != "eng_arnaldo":
		_fail("Expected the original lever-arm article and corresponding test-track dialogue")
		return
	for row: Dictionary in demo_arm.cases:
		var offset := demo_arm.estimated_minus_physical_body_m as Array
		var angle := deg_to_rad(float(row.map_yaw_degrees))
		var enu := Vector3(float(offset[0]) * cos(angle) - float(offset[1]) * sin(angle),
			float(offset[0]) * sin(angle) + float(offset[1]) * cos(angle), float(offset[2]))
		if not enu.is_equal_approx(Vector3(row.offset_enu_m[0], row.offset_enu_m[1], row.offset_enu_m[2])):
			_fail("Original lever-arm teaching fixture drifted")
			return
	for locale: String in ["en-US", "pt-BR"]:
		var article: Dictionary = lever.article
		if not await _check(panel, article.title[locale], article.example[locale],
				article.unit_effect[locale], article.model_limit[locale], "", false):
			return
		var note := panel.get_node("Note") as Label
		if "Geopédia · 23/27" != panel.get_node("Heading").text or not track.cue.text[locale] in note.text \
				or not root.get_visible_rect().encloses(note.get_global_rect()) \
				or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible \
				or panel.get_node("RelatedArticle").visible or files != DirAccess.get_files_at("user://"):
			_fail("Lever-arm archive lost the visible original cue or read-only boundary")
			return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	print("GSA_OTA_ORIGINAL_LEVER_RETURN_PASS 2")
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	var exposure: Dictionary = preload("res://campaign/geopedia_exposure.json").data
	if exposure.id != "geopedia.exposure_blur" or exposure.scope != "original_reference_not_mission_gate":
		_fail("Expected the original exposure reference")
		return
	for locale: String in ["en-US", "pt-BR"]:
		var article: Dictionary = exposure.article
		if not await _check(panel, article.title[locale], article.example[locale],
				article.unit_effect[locale], article.model_limit[locale], "", false):
			return
		if panel.get_node("Heading").text != "Geopédia · 22/27" or panel.get_node("Forecast").visible \
				or panel.get_node("ForecastResult").visible or not panel.get_node("RelatedArticle").visible:
			_fail("Exposure reference lost original lens control or did not fit")
			return
		var example: Dictionary = exposure.teaching_example
		var note: String = panel.get_node("Note").text
		for row: Dictionary in example.cases:
			var blur := float(example.fx_px) * float(example.exposure_s) * float(row.eastward_mps) / float(example.forward_range_m)
			var shown := "%.2f px" % blur
			if locale == "pt-BR":
				shown = shown.replace(".", ",")
			if not note.contains(shown) or not note.contains("%d m/s" % row.eastward_mps) \
					or not is_equal_approx(blur, row.expected_blur_px):
				_fail("The fixed-exposure example changed")
				return
		if not await _focus_by_keyboard("RelatedArticle"):
			return
		await _key(KEY_ENTER)
		if not await _check(panel, "Obstrução da lente na cidade" if locale == "pt-BR" else "City camera lens obstruction", "12%", "20%", "40%", "65%", false):
			return
		if not panel.get_node("Explanation").text.contains("20%") or not root.get_visible_rect().encloses(panel.get_node("RelatedArticle").get_global_rect()) or not root.get_visible_rect().encloses(panel.get_node("Note").get_global_rect()) or files != DirAccess.get_files_at("user://"):
			_fail("City lens lesson missing reference or altered save")
			return
		if not await _focus_by_keyboard("RelatedArticle"):
			return
		await _key(KEY_ENTER)
		if not await _check(panel, article.title[locale], article.example[locale], article.unit_effect[locale], article.model_limit[locale], "", false):
			return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	print("GSA_OTA_GEOPEDIA_EXPOSURE_PASS 2")
	print("GSA_OTA_GEOPEDIA_CITY_LENS_PASS 2")
	var privacy: Dictionary = preload("res://campaign/geopedia_privacy.json").data
	if privacy.id != "geopedia.privacy" or privacy.scope != "original_reference_not_mission_gate":
		_fail("Expected the original read-only privacy reference")
		return
	var demo: Dictionary = privacy.teaching_example
	for locale: String in ["en-US", "pt-BR"]:
		var row: Dictionary = privacy.article
		if not await _check(panel, row.title[locale], row.example[locale],
				row.unit_effect[locale], row.model_limit[locale], "", false):
			return
		var note: String = panel.get_node("Note").text
		if not note.contains("20/26") or note.count("20/20") != 2 or not note.contains("0/26") \
				or not root.get_visible_rect().grow(-8).encloses(panel.get_node("Note").get_global_rect()):
			_fail("Missing selected privacy examples or text does not fit")
			return
		if panel.get_node("Heading").text != "Geopédia · 21/27" or not note.contains("%d×%d" % [demo.width_px, demo.height_px]) \
				or demo.raw_source_changes != 0 or files != DirAccess.get_files_at("user://") \
				or dirs != DirAccess.get_directories_at("user://") or panel.get_node("Forecast").visible \
				or panel.get_node("ForecastResult").visible or panel.get_node("RelatedArticle").visible:
			_fail("The read-only privacy example changed saves, layout, or command availability")
			return
		for index in demo.authorized_zero_based_pixels.size():
			var box: Array = demo.authorized_zero_based_pixels[index]
			if not note.contains("(%d,%d)" % [box[0], box[1]]) \
					or box[1] * demo.width_px + box[0] != demo.expected_changed_indices[index]:
				_fail("The privacy reference lost its exact thumbnail locations")
				return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Next"):
		return
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER) # Original LiDAR preview.
	await _key(KEY_ENTER) # Boresight archive, then wrap.
	if not await _check(panel, "São Datum Local Frame & Map Projections", "[0.0, 0.0, 12.5]", "[100.0, 200.0, 12.5]"):
		return
	if not await _focus_by_keyboard("Back"):
		return
	print("GSA_OTA_GEOPEDIA_PRIVACY_PASS 2")
	if not await _tabs_to("Next", 2):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Ellipsoidal (h) vs Orthometric (H) Heights", "112.500", "102.500", "102.300", "0.200"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Control Targets vs Independent Checkpoints", "after fitting", "can no longer count"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Coverage & Field vs Official QC", cells, facades, "95%", "facade gate fails"):
		return
	var lidar_catalog: Dictionary = preload("res://campaign/geopedia_lidar_occlusion.json").data
	if lidar_catalog.id != "geopedia.lidar_occlusion" or lidar_catalog.scope != "original_reference_not_mission_gate":
		_fail("Expected original read-only LiDAR field advice")
		return
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	var lidar: Dictionary = lidar_catalog.article
	for locale: String in ["en-US", "pt-BR"]:
		if not await _check(panel, lidar.title[locale], lidar.example[locale], lidar.unit_effect[locale], lidar.model_limit[locale], "", false):
			return
		if panel.get_node("Example").text != lidar.example[locale] or panel.get_node("Forecast").visible \
				or panel.get_node("ForecastResult").visible \
				or panel.get_node("Explanation").text != "%s\n\n%s" % [lidar.unit_effect[locale], lidar.model_limit[locale]] \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("RelatedArticle").get_global_rect()):
			_fail("LiDAR original text, read-only scope or keyboard layout changed")
			return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Coverage & Field vs Official QC", cells, facades, "95%", "facade gate fails"):
		return
	print("GSA_OTA_GEOPEDIA_LIDAR_OCCLUSION_PASS 2")
	var returns_catalog: Dictionary = preload("res://campaign/geopedia_lidar_returns.json").data
	if returns_catalog.id != "geopedia.lidar_returns" or returns_catalog.scope != "original_reference_not_mission_gate":
		_fail("Expected original read-only LiDAR multiple returns")
		return
	if not await _focus_by_keyboard("Forecast"):
		return
	await _key(KEY_ENTER)
	var returns: Dictionary = returns_catalog.article
	var numbers: Array = returns_catalog.teaching_example.accepted_ranges_m
	for locale: String in ["en-US", "pt-BR"]:
		if not await _check(panel, returns.title[locale], returns.example[locale], returns.unit_effect[locale], returns.model_limit[locale], "", false):
			return
		if panel.get_node("Explanation").text != "%s\n\n%s" % [returns.unit_effect[locale], returns.model_limit[locale]] \
				or panel.get_node("RelatedArticle").visible or panel.get_node("ForecastResult").visible \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("Forecast").get_global_rect()):
			_fail("LiDAR returns text, read-only scope or viewport changed")
			return
		var note: String = panel.get_node("Note").text
		for distance in numbers:
			if not "%d m" % int(distance) in note:
				_fail("LiDAR returns lesson lost a teaching distance")
				return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _check_lidar_material(panel, files, dirs):
		return
	if not await _focus_by_keyboard("Forecast"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Coverage & Field vs Official QC", cells, facades, "95%", "facade gate fails"):
		return
	if not await _focus_by_keyboard("Next"):
		return
	print("GSA_OTA_GEOPEDIA_LIDAR_RETURNS_PASS 2")
	await _key(KEY_ENTER)
	if not await _check(panel, "Consecutive Frame Overlap", "70%, 60%, and 50%", "larger footprint",
			"Missing geometry is not zero overlap", "required strips only"):
		return
	if not await _check_entry_rig(panel, files, dirs) or not await _check_rig_overlap(panel, files, dirs):
		return
	if not await _focus_by_keyboard("Next"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Rain and Camera Exposure", "22:00", "01:00",
			"shorter exposure", "rain alone does not"):
		return
	if panel.get_node("Heading").text != "Geopédia · 6/27":
		_fail("Drainage rain reference should remain the sixth topic")
		return
	if not await _tabs_to("Language", 1):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Chuva e Exposição da Câmera", "22:00", "01:00",
			"exposição mais curta", "não a chuva por si só"):
		return
	if not await _tabs_to("Forecast", 2):
		return
	var result: Label = panel.get_node("ForecastResult")
	if result.visible:
		_fail("Do not show a forecast step before the player advances it")
		return
	for expected_step: String in ["00:59: Ainda não chove", "01:00: Começa a chover",
			"04:00: É o prazo", "05:30: Último instante", "05:30:01: A missão original expirou",
			"00:59: Ainda não chove"]:
		await _key(KEY_ENTER)
		if not result.visible or not result.text.begins_with(expected_step) \
				or not root.get_visible_rect().grow(-12).encloses(result.get_global_rect()):
			_fail("Forecast example does not match its original clock sample: " + result.text)
			return
	var render := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
	if not render.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(render.path_join("forecast-example-pt.png")) != OK:
			_fail("Could not record the forecast example")
			return
	if not await _focus_by_keyboard("Language"):
		return
	await _key(KEY_ENTER)
	if not result.text.begins_with("00:59: Before rain"):
		_fail("Language change must retain the same forecast instant")
		return
	if not await _check_hist02_briefing(panel):
		return
	if not await _focus_by_keyboard("Language"):
		return
	await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	if result.visible or panel.get_node("Forecast").visible:
		_fail("Forecast controls must not appear in another reference topic")
		return
	if not await _check(panel, "Sobreposição Entre Quadros Consecutivos", "70%, 60% e 50%", "maior retângulo",
			"Geometria ausente não é sobreposição zero", "faixas exigidas"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Cobertura de Campo vs CQ Oficial", cells, facades, "95%", "exigidas falha"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Pontos de Controle vs Checkpoints Independentes", "após o ajuste", "não pode"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Altitudes Elipsoidal (h) e Ortométrica (H)", "102.500", "102.300", "0.200"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Frame Local de São Datum e Projeções", "[100.0, 200.0, 12.5]", "nem fuso UTM real"):
		return
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	await _key(KEY_ENTER) # Step past boresight and the earlier archives to exposure.
	if not await _check(panel, exposure.article.title["pt-BR"], exposure.article.example["pt-BR"],
			exposure.article.model_limit["pt-BR"], "", "", false):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, privacy.article.title["pt-BR"], privacy.article.example["pt-BR"],
			privacy.article.model_limit["pt-BR"], "", "", false):
		return
	await _key(KEY_ENTER)
	var sidewalk_archive: Dictionary = Hist03Voices.data
	if sidewalk_archive.scope != "original_dialogue_only" or sidewalk_archive.mission_id != "HIST-03" \
			or sidewalk_archive.source.original_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" \
			or sidewalk_archive.beats.size() != 5 or sidewalk_archive.beats[4].previewable:
		_fail("Original sidewalk mission dialogue source or completion gate changed")
		return
	for locale: String in ["pt-BR", "en-US"]:
		var pt := locale == "pt-BR"
		var speakers := ["Inspetora Bia" if pt else "Inspector Bia", "Dona Clara",
			"Engenheiro Arnaldo" if pt else "Engineer Arnaldo", "Inspetora Bia" if pt else "Inspector Bia"]
		var lines := []
		for i in 4:
			lines.append("%s: %s" % [speakers[i], sidewalk_archive.beats[i].text[locale]])
		var title := "HIST-03 · Calçada acessível" if pt else "HIST-03 · Accessible sidewalk"
		if not await _check(panel, title, lines[0], lines[1], lines[2], lines[3], false):
			return
		var note: String = panel.get_node("Note").text
		var body: String = panel.get_node("Example").text + "\n" + panel.get_node("Explanation").text
		if body != "\n".join(lines) or body.contains(sidewalk_archive.beats[4].text[locale]) \
				or not note.contains("Não inicia o HIST-03" if pt else "does not start HIST-03") \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("Note").get_global_rect()) \
				or panel.get_node("Heading").text != "Geopédia · 20/27" \
				or panel.get_node("Forecast").visible or result.visible:
			_fail("Original sidewalk briefing must fit without exposing its earned delivery or controls")
			return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Previous"):
		return
	print("GSA_OTA_HIST03_ORIGINAL_BRIEF_PASS 8")
	await _key(KEY_ENTER)
	if not await _check(panel, "Catálogo original da frota", "Amarelo geodésico (padrão)",
			"Cacarejo (45 Coords)", "Preços de referência", "não se compra nem se equipa", false):
		return
	if panel.get_node("Heading").text != "Geopédia · 19/27" or panel.get_node("Forecast").visible or result.visible:
		_fail("The fleet catalog must remain the nineteenth read-only page")
		return
	if not await _tabs_to("Language", 2):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Original fleet catalog", "Geodetic yellow (default)", "GNSS badge (40 Coords)",
			"Chicken cackle (45 Coords)", "Nothing to buy or equip", false):
		return
	var names: String = panel.get_node("Example").text
	for reference: String in ["60 Coords", "90 Coords", "Compass rose (default)", "75 Coords",
			"Standard (default)", "70 Coords"]:
		if not names.contains(reference):
			_fail("Missing original fleet option: " + reference)
			return
	await _key(KEY_ENTER)
	if not await _tabs_to("Previous", 3):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Eventos e desvios na cidade", "Trio elétrico", "não fecham ruas", "", "", false):
		return
	if result.visible or not panel.get_node("Forecast").visible or not await _tabs_to("Forecast", 4):
		_fail("Prepared detour controls should start with no selected example.")
		return
	for detour_witness: String in ["120 segundos reais", "Única ponte fechada", "sem saída", "aos 120 s", "0,035"]:
		await _key(KEY_ENTER)
		if not result.visible or not result.text.contains(detour_witness) \
				or not root.get_visible_rect().grow(-12).encloses(result.get_global_rect()):
			_fail("Detour example missing, incorrect or outside the page: " + detour_witness)
			return
	var lifecycle_capture := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
	if not lifecycle_capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(lifecycle_capture.path_join("city-event-lifecycle-pt.png")) != OK:
			return _fail("Could not capture Portuguese lifecycle example")
	if not await _tabs_to("Language", 3):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "City events and detours", "street marathon", "do not start an event", "", "", false) \
			or not result.text.contains("at 21 s") or not result.text.contains("At 120 s") or not result.text.contains("0.035"):
		_fail("Language change should retain the current detour example.")
		return
	if not lifecycle_capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(lifecycle_capture.path_join("city-event-lifecycle-en.png")) != OK:
			return _fail("Could not capture English lifecycle example")
	print("GSA_OTA_CITY_EVENT_LIFECYCLE_UI_PASS 2")
	await _key(KEY_ENTER)
	if not await _tabs_to("Previous", 3):
		return
	await _key(KEY_ENTER)
	for locale: String in ["pt-BR", "en-US"]:
		var station: String = NewsCatalog.data.station[locale]
		if not await _focus_by_keyboard("Forecast"):
			return
		for number in 3:
			var bulletin: Dictionary = NewsCatalog.data.bulletins[number]
			var title := station + (" · Locutor Lucas" if locale == "pt-BR" else " · Anchor Lucas")
			if not await _check(panel, title, bulletin.headline[locale], bulletin.text[locale], "", "", false):
				return
			var move: Button = panel.get_node("Forecast")
			if result.visible or not move.text.ends_with("(%d/3)" % [number + 1]) \
					or not root.get_visible_rect().grow(-12).encloses(move.get_global_rect()):
				_fail("The news should remain a readable, read-only transcript")
				return
			# Retain the third bulletin on language change, then wrap in English.
			if number < 2 or locale == "en-US":
				await _key(KEY_ENTER)
		if locale == "pt-BR":
			if not await _focus_by_keyboard("Language"):
				return
			await _key(KEY_ENTER)
			if not panel.get_node("Explanation").text.contains(NewsCatalog.data.bulletins[2].text["en-US"]):
				_fail("Switching language lost the selected bulletin")
				return
			if not await _tabs_to("Forecast", 2):
				return
			await _key(KEY_ENTER)
			if not await _focus_by_keyboard("Language"):
				return
	if not await _focus_by_keyboard("Language"):
		return
	await _key(KEY_ENTER)
	var phone: Dictionary = preload("res://campaign/dispatch_payphone.json").data
	if phone.id != "dispatch_payphone" or phone.scope != "original_procedural_dispatch_reference_only":
		_fail("Expected only the original archived dispatch labels")
		return
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	for locale: String in ["pt-BR", "en-US"]:
		var archive: Dictionary = phone.localized[locale]
		if not await _check(panel, archive.speaker, archive.beacon, archive.prompt, archive.unavailable, "", false):
			return
		var note: Label = panel.get_node("Note")
		var related: Button = panel.get_node("RelatedArticle")
		var required_note := "não aceitam contratos" if locale == "pt-BR" else "do not accept contracts"
		if panel.get_node("Forecast").visible or result.visible or not note.text.contains(required_note) \
				or not root.get_visible_rect().grow(-12).encloses(related.get_global_rect()):
			_fail("The original payphone text must not display a live offer or overflow")
			return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	var first: Dictionary = NewsCatalog.data.bulletins[0]
	if not await _check(panel, NewsCatalog.data.station["pt-BR"] + " · Locutor Lucas",
			first.headline["pt-BR"], first.text["pt-BR"], "", "", false):
		return
	print("GSA_OTA_GEOPEDIA_DISPATCH_PAYPHONE_PASS 2")
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	var historical_entry: Dictionary = MarksCatalog.data.article
	if MarksCatalog.data.entry_id != "geopedia_historical_geodesy" or MarksCatalog.data.scope != "read_only_reference":
		_fail("Historical survey marks lost their original ID or read-only scope")
		return
	for locale: String in ["pt-BR", "en-US"]:
		if not await _check(panel, historical_entry.title[locale], historical_entry.example[locale],
				historical_entry.unit_effect[locale], historical_entry.model_limit[locale], "", false):
			return
		var note: String = panel.get_node("Note").text
		var expected_note := "Não registra ocupação" if locale == "pt-BR" else "No occupation recorded"
		if not note.contains(expected_note) or panel.get_node("Forecast").visible or result.visible:
			_fail("Historical marks are a readable reference, not a new activity")
			return
		if locale == "pt-BR":
			if not await _tabs_to("Language", 2):
				return
			await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	if not await _tabs_to("Previous", 2):
		return
	await _key(KEY_ENTER)
	var orla: Dictionary = OrlaCatalog.data
	if orla.station_id != "radio_orla_tropica" or orla.speaker_id != "dj_sol" \
			or orla.scope != "read_only_transcripts" or orla.programs.size() != 3:
		_fail("The waterfront radio lost its original station or archive scope")
		return
	for locale: String in ["pt-BR", "en-US"]:
		if not await _focus_by_keyboard("Forecast"):
			return
		for i in 3:
			var show_item: Dictionary = orla.programs[i]
			if not await _check(panel, orla.station[locale] + " · DJ Sol",
					show_item.heading[locale], show_item.transcript[locale], "", "", false):
				return
			if result.visible or panel.get_node("Note").text != orla.archive_note[locale] \
					or not panel.get_node("Forecast").text.ends_with("(%d/3)" % (i+1)):
				_fail("Waterfront programs must remain archive-only and cycle")
				return
			if i < 2 or locale == "en-US":
				await _key(KEY_ENTER)
		if locale == "pt-BR":
			if not await _focus_by_keyboard("Language"):
				return
			await _key(KEY_ENTER)
			if panel.get_node("Explanation").text != orla.programs[2].transcript["en-US"]:
				_fail("Switching language lost the waterfront program")
				return
			if not await _focus_by_keyboard("Forecast"):
				return
			await _key(KEY_ENTER)
	var short_radio: Dictionary = preload("res://campaign/original_radio_locales.json").data
	if short_radio.scope != "read_only_localization_archive_not_campaign_broadcast" or short_radio.stations.size() != 3:
		_fail("The short subtitles must stay distinct from the campaign station archive")
		return
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	for locale: String in ["en-US", "pt-BR"]:
		if not await _focus_by_keyboard("Forecast"):
			return
		for index in 3:
			var station: Dictionary = short_radio.stations[index]
			var line2: String = station.cues[1].text[locale]
			var line3: String = station.cues[2].text[locale]
			if not await _check(panel, station.label.text[locale], station.cues[0].text[locale], line2, line3, "", false):
				return
			if panel.get_node("Explanation").text != "%s\n\n%s" % [line2, line3] or result.visible \
					or not panel.get_node("Forecast").text.ends_with("(%d/3)" % (index+1)) \
					or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
				_fail("The localized subtitles changed their order, exposed a control, or changed saves")
				return
			await _key(KEY_ENTER)
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, orla.station["en-US"] + " · DJ Sol",
			orla.programs[0].heading["en-US"], orla.programs[0].transcript["en-US"], "", "", false):
		return
	print("GSA_OTA_ORIGINAL_RADIO_LOCALES_PASS 6")
	if not await _focus_by_keyboard("Language"):
		return
	await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	var voices: Dictionary = MentorCatalog.data
	if voices.scope != "read_only_campaign_cues" or voices.cues.size() != 3:
		_fail("The mentor archive lost its read-only source")
		return
	for locale: String in ["pt-BR", "en-US"]:
		var is_pt := locale == "pt-BR"
		var title := "Vozes da campanha de São Datum" if is_pt else "São Datum campaign voices"
		var speakers := ["Dona Clara", "Arnaldo", "Inspetora Bia" if is_pt else "Inspector Bia"]
		var cue := []
		for i in 3:
			cue.append("%s: %s" % [speakers[i], voices.cues[i].text[locale]])
		if not await _check(panel, title, cue[0], cue[1], cue[2], "", false):
			return
		if panel.get_node("Example").text != cue[0] \
				or panel.get_node("Explanation").text != "%s\n\n%s" % [cue[1], cue[2]] \
				or panel.get_node("Forecast").visible or result.visible \
				or not panel.get_node("Note").text.contains("Não aceita" if is_pt else "No contract"):
			_fail("Mentor dialogue changed or exposed an action")
			return
		if is_pt:
			if not await _tabs_to("Language", 2):
				return
			await _key(KEY_ENTER)
	print("GSA_OTA_CAMPAIGN_MENTOR_VOICES_PASS 3")
	if not await _check_mentor_response_archive(panel, files, dirs, render):
		return
	if not await _focus_by_keyboard("Language"):
		return
	await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Desafio da Gimbalina", "200 m", "±5°", "95%", "não paga Coords"):
		return
	if panel.get_node("Forecast").visible or result.visible:
		_fail("An optional Park Sprint reference must not start the activity")
		return
	if not await _tabs_to("Language", 2):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Gimbalina’s Park Sprint", "200 m", "20 s", "24 s", "pay no Coords"):
		return
	if not render.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(render.path_join("park-sprint-en.png")) != OK:
			_fail("Could not record the English Park Sprint entry")
			return
	await _key(KEY_ENTER)
	if not render.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(render.path_join("park-sprint-pt.png")) != OK:
			_fail("Could not record the Portuguese Park Sprint entry")
			return
	if not await _tabs_to("Previous", 3):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Geodésia FM · Professora Helena", "refletir sinais GNSS",
			"separação calibrada", "velocidade zero", "sozinho não comprova"):
		return
	if not await _tabs_to("Language", 2):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Geodesy FM · Professor Helena", "reflect GNSS signals",
			"calibrated separation", "zero-velocity observation", "alone does not prove"):
		return
	await _key(KEY_ENTER)
	if result.visible or panel.get_node("Forecast").text != "Ler programa original":
		_fail("Expected a read-only switch from Helena’s notes to the original broadcast")
		return
	if not await _focus_by_keyboard("Forecast"):
		return
	await _key(KEY_ENTER)
	var helena: Dictionary = HelenaCatalog.data
	if helena.scope != "read_only_original_technical_broadcast" or helena.cues.size() != 3:
		_fail("Helena’s archive scope or cue count changed")
		return
	for locale: String in ["pt-BR", "en-US"]:
		var heading: String = "%s · %s" % [helena.station[locale], helena.host[locale]]
		var rows: Array = helena.cues
		if not await _check(panel, heading, rows[0].text[locale], rows[1].text[locale], rows[2].text[locale], "", false):
			return
		var note: String = panel.get_node("Note").text
		var note_check := "não comprova uma parada" if locale == "pt-BR" else "alone does not prove a stop"
		var formula_check := "não é uma fórmula de erro" if locale == "pt-BR" else "not an error formula"
		if panel.get_node("Example").text != rows[0].text[locale] \
				or panel.get_node("Explanation").text != "%s\n\n%s" % [rows[1].text[locale], rows[2].text[locale]] \
				or result.visible or not note.contains(note_check) or not note.contains(formula_check) \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("Forecast").get_global_rect()):
			_fail("Original broadcast content, boundary, or viewport changed")
			return
		if locale == "pt-BR":
			if not await _focus_by_keyboard("Language"):
				return
			await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Forecast"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Geodesy FM · Professor Helena", "reflect GNSS signals",
			"calibrated separation", "zero-velocity observation", "alone does not prove", false):
		return
	print("GSA_OTA_GEODESY_FM_ORIGINAL_ARCHIVE_PASS 3")
	var gnss: Dictionary = preload("res://campaign/geopedia_base_rtk_ppk.json").data
	if gnss.id != "geopedia.base_rtk_ppk" or gnss.scope != "original_reference_not_mission_gate":
		_fail("Expected original read-only GNSS base text")
		return
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	for locale: String in ["en-US", "pt-BR"]:
		var base: Dictionary = gnss.article
		if not await _check(panel, base.title[locale], base.example[locale], base.unit_effect[locale], base.model_limit[locale], "", false):
			return
		if panel.get_node("Note").text != gnss.shared_rule.notes[locale] or result.visible or panel.get_node("Forecast").visible \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("RelatedArticle").get_global_rect()):
			_fail("Original GNSS base lesson lost its shared timing note or keyboard viewport")
			return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Geodesy FM · Professor Helena", "reflect GNSS signals",
			"calibrated separation", "zero-velocity observation", "alone does not prove", false):
		return
	print("GSA_OTA_GEOPEDIA_GNSS_BASE_PASS 2")
	if not await _focus_by_keyboard("Language"):
		return
	await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Facções fictícias de São Datum", "Sindicato do Marco Torto",
			"MapaFácil S/A", "não é uma facção", "autorizar a coleta"):
		return
	if not _check_faction_catalog(panel, "pt-BR"):
		return
	if not await _tabs_to("Language", 2):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Fictional factions of São Datum", "Crooked Benchmark Syndicate",
			"EasyMap Inc.", "not a faction", "does not start an encounter"):
		return
	if not _dock_quote(panel, "en-US", "does not change your mode"):
		return
	if not _check_faction_catalog(panel, "en-US"):
		return
	await _key(KEY_ENTER)
	if not _dock_quote(panel, "pt-BR", "não muda o modo"):
		return
	print("GSA_OTA_GEOPEDIA_ORIGINAL_PORT_FOREMAN_PASS 2")
	for name: String in ["Cartel do Cimento", "Máfia do Mapa Velho", "Sociedade da Terra Plana"]:
		if not String(panel.get_node("Example").text).contains(name):
			_fail("Falta uma facção original: " + name)
			return
	if panel.get_node("Forecast").visible or result.visible or not panel.get_node("RelatedArticle").visible \
			or panel.get_node("RelatedArticle").text != "Ver paletas originais" or not panel.get_node("CalmPolicyReference").visible:
		_fail("A read-only faction overview must expose the palette and Calm policy references, not practice controls")
		return
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	var rack: Dictionary = RackCatalog.data
	if rack.scope != "prepared_reference_only" or rack.cases.size() != 4 \
			or rack.cases[1].expected_revision != null or rack.component != "original_body_x_m":
		_fail("Rack history lost its prepared scope or future-revision rejection")
		return
	for is_pt: bool in [true, false]:
		var heading := "Histórico da montagem da câmera" if is_pt else "Camera mount history"
		var until := "24,999 s" if is_pt else "24.999 s"
		var moved := "−0,35 m" if is_pt else "−0.35 m"
		var estimate := "+0,25 m" if is_pt else "+0.25 m"
		var difference := "0,60 m" if is_pt else "0.60 m"
		if not await _check(panel, heading, until, moved, estimate, difference, false):
			return
		var note: String = panel.get_node("Note").text
		var details: String = panel.get_node("Explanation").text
		var qc := "não é o RMSE" if is_pt else "not survey RMSE"
		var dmi_label := "Ler artigo sobre DMI e velocidade zero" if is_pt else "Read DMI and zero-velocity article"
		if result.visible or not panel.get_node("Forecast").visible \
				or panel.get_node("Forecast").text != dmi_label or not details.contains(qc) \
				or not details.contains("12 s") or not details.contains("25 s") or not details.contains("26 s") \
				or not note.contains("Valores didáticos" if is_pt else "Prepared numbers"):
			_fail("Rack lesson lost an authored boundary or gained a live action")
			return
		if is_pt:
			if not await _focus_by_keyboard("Language"):
				return
			await _key(KEY_ENTER)
	print("GSA_OTA_MOUNT_REVISION_REFERENCE_PASS 4")
	if not await _focus_by_keyboard("Forecast"):
		return
	await _key(KEY_ENTER)
	var dmi: Dictionary = DmiCatalog.data
	if dmi.id != "geopedia.dmi_zupt" or dmi.scope != "original_reference_not_mission_gate":
		_fail("Original DMI entry lost its archive scope")
		return
	for locale: String in ["en-US", "pt-BR"]:
		var original: Dictionary = dmi.article
		if not await _check(panel, original.title[locale], original.example[locale],
				original.unit_effect[locale], original.model_limit[locale], "", false):
			return
		var limit := "does not record a portal stop" if locale == "en-US" else "não registra uma parada no túnel"
		if result.visible or not panel.get_node("Note").text.contains(limit) \
				or panel.get_node("Forecast").text not in ["Show camera mount history", "Mostrar histórico da montagem"]:
			_fail("DMI article exposed a live action or lost its return")
			return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Forecast"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Camera mount history", "24.999 s", "−0.35 m", "+0.25 m", "0.60 m", false):
		return
	if not await _focus_by_keyboard("Language"):
		return
	print("GSA_OTA_GEOPEDIA_DMI_ZUPT_PASS 2")
	var bench_catalog: Dictionary = preload("res://campaign/geopedia_camera_calibration.json").data
	if bench_catalog.id != "geopedia.camera_calibration" or bench_catalog.scope != "original_reference_not_mission_gate":
		_fail("Expected original camera calibration reference")
		return
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	var calibration: Dictionary = bench_catalog.article
	for locale: String in ["en-US", "pt-BR"]:
		if not await _check(panel, calibration.title[locale], calibration.example[locale], calibration.unit_effect[locale], calibration.model_limit[locale], "", false):
			return
		var example: Dictionary = bench_catalog.prepared_validation
		var error := "%.3f" % float(example.cases[0].expected_rmse_px)
		var limit := "%.2f" % float(example.maximum_holdout_rmse_px)
		if locale == "pt-BR":
			error = error.replace(".", ",")
			limit = limit.replace(".", ",")
		if result.visible or panel.get_node("Forecast").visible \
				or panel.get_node("Example").text != calibration.example[locale] \
				or panel.get_node("Explanation").text != "%s\n\n%s" % [calibration.unit_effect[locale], calibration.model_limit[locale]] \
				or not panel.get_node("Note").text.contains(error + " px") or not panel.get_node("Note").text.contains(limit + " px") \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("RelatedArticle").get_global_rect()):
			_fail("Camera bench article text, held-out value or keyboard viewport changed")
			return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Camera mount history", "24.999 s", "−0.35 m", "+0.25 m", "0.60 m", false):
		return
	if not await _focus_by_keyboard("Language"):
		return
	print("GSA_OTA_GEOPEDIA_CAMERA_BENCH_PASS 2")

	await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Sincronização temporal", "0,20 m para a frente a 10 m/s",
			"0,10 m a 5 m/s", "nas duas velocidades", "não há pose utilizável"):
		return
	if not await _tabs_to("Language", 2):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Time synchronization", "0.20 m forward at 10 m/s",
			"0.10 m at 5 m/s", "at either speed", "no usable pose"):
		return
	if not await _focus_by_keyboard("Forecast"):
		return
	await _key(KEY_ENTER)
	var timing: Dictionary = TimingCatalog.data
	if timing.article_id != "geopedia_time_sync" or timing.scope != "read_only_reference":
		_fail("Expected the original read-only time synchronization article")
		return
	for locale: String in ["en-US", "pt-BR"]:
		var original: Dictionary = timing.text[locale]
		if not await _check(panel, original.title, original.example, original.unit_effect,
				original.model_limit, "", false):
			return
		if panel.get_node("Note").text != timing.display_note[locale] or result.visible \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("Forecast").get_global_rect()) \
				or panel.get_node("Example").text != original.example \
				or panel.get_node("Explanation").text != "%s\n\n%s" % [original.unit_effect, original.model_limit]:
			_fail("Original timing article changed, overflowed, or exposed a live result")
			return
		if locale == "en-US":
			if not await _focus_by_keyboard("Language"):
				return
			await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Forecast"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Sincronização temporal", "0,20 m para a frente a 10 m/s",
			"0,10 m a 5 m/s", "nas duas velocidades", "não há pose utilizável", false):
		return
	print("GSA_OTA_GEOPEDIA_ORIGINAL_TIME_SYNC_PASS 2")
	var drift_catalog: Dictionary = preload("res://campaign/geopedia_trajectory_drift.json").data
	if drift_catalog.id != "geopedia.trajectory_drift" or drift_catalog.scope != "original_reference_not_mission_gate":
		_fail("Expected original read-only drift reference")
		return
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	var drift: Dictionary = drift_catalog.article
	for locale: String in ["pt-BR", "en-US"]:
		if not await _check(panel, drift.title[locale], drift.example[locale],
				drift.unit_effect[locale], drift.model_limit[locale], "", false):
			return
		if panel.get_node("Example").text != drift.example[locale] or result.visible or not panel.get_node("Forecast").visible \
				or panel.get_node("Explanation").text != "%s\n\n%s" % [drift.unit_effect[locale], drift.model_limit[locale]] \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("RelatedArticle").get_global_rect()) \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("Forecast").get_global_rect()):
			_fail("The drift page changed the original article or controls")
			return
		if not await _focus_by_keyboard("Language"):
			return
		await _key(KEY_ENTER)
	if not await _check_original_navigation_map(panel, files, dirs, true):
		return
	if not await _focus_by_keyboard("RelatedArticle"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Sincronização temporal", "0,20 m para a frente a 10 m/s",
			"0,10 m a 5 m/s", "nas duas velocidades", "não há pose utilizável", false):
		return
	print("GSA_OTA_GEOPEDIA_TRAJECTORY_DRIFT_PASS 2")
	if not await _focus_by_keyboard("Previous"):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Largura da Calçada e Altura da Guia", "plano horizontal", "não aprova"):
		return
	if not await _tabs_to("Forecast", 4) or result.visible:
		_fail("Other practice must not reveal sidewalk results")
		return
	for marks: Array in [["+0,15 m", "0,000 m", "Dentro"], ["−0,15 m", "0,212 m", "Acima"]]:
		await _key(KEY_ENTER)
		if not result.visible or not result.text.contains(marks[0]) or not result.text.contains(marks[1]) \
				or not result.text.contains(marks[2]) or not root.get_visible_rect().grow(-12).encloses(result.get_global_rect()):
			_fail("Incorrect sidewalk teaching result: " + result.text)
			return
	if not await _tabs_to("RelatedArticle", 1) or not await _tabs_to("Language", 3):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Sidewalk Width and Curb Height", "horizontal plane", "does not approve") \
			or not result.text.contains("0.212 m. Above"):
		_fail("Language switch must preserve the sidewalk practice step")
		return
	if not render.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(render.path_join("sidewalk-step-en.png")) != OK:
			_fail("Could not record sidewalk result")
			return
	await _key(KEY_ENTER)
	if not await _tabs_to("Forecast", 2) or not await _tabs_to("RelatedArticle", 1) \
			or not await _tabs_to("Previous", 1):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Duas Vistas e Paralaxe", "mesma posição", "5°", "à frente"):
		return
	if not await _tabs_to("Forecast", 4):
		return
	if result.visible:
		_fail("Rain-clock progress must not reveal a camera-practice result")
		return
	for expected_pair: Array in [["Primeira foto", "0/1"], ["Mesma posição", "0/1"], ["Mova 3 m", "1/1"]]:
		await _key(KEY_ENTER)
		if not result.visible or not result.text.begins_with(expected_pair[0]) 				or not result.text.contains(expected_pair[1]) 				or not root.get_visible_rect().grow(-12).encloses(result.get_global_rect()):
			_fail("Wrong camera practice result: " + result.text)
			return
	if not await _tabs_to("DrainagePractice", 1) or not await _tabs_to("Language", 3):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Two Views and Parallax", "same position", "5°", "in front") 			or not result.text.begins_with("Move 3 m sideways: 1/1"):
		_fail("Language switch must preserve the camera practice step")
		return
	if not render.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(render.path_join("parallax-step-en.png")) != OK:
			_fail("Could not record the camera practice result")
			return
	await _key(KEY_ENTER)
	if not await _tabs_to("Forecast", 2) or not await _tabs_to("DrainagePractice", 1) or not await _tabs_to("Previous", 1):
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Chuva e Exposição da Câmera", "número de fotos", "fotos borradas") 			or not result.text.begins_with("00:59: Ainda não chove"):
		_fail("Camera practice must not alter the rain-clock exercise")
		return
	await _key(KEY_ENTER)
	if not await _check(panel, "Sobreposição Entre Quadros Consecutivos", "2 Hz", "10 m × 2 m"):
		return
	await _key(KEY_ESCAPE)
	if not await _scene(STORY) or not current_scene.get_node("Center/Content/Back").has_focus() \
			or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
		_fail("Reference must return to Story without writing a save")
		return
	print("GSA_OTA_GEOPEDIA_CAMERA_PARALLAX_PASS 3")
	print("GSA_OTA_GEOPEDIA_SIDEWALK_RELATIVE_PASS 2")
	print("GSA_OTA_GEOPEDIA_TIME_SYNC_PASS 2")
	print("GSA_OTA_GEOPEDIA_FACTIONS_PASS 5")
	print("GSA_OTA_SHARED_FACTION_CATALOG_PASS 10")
	print("GSA_OTA_GEODESY_FM_TRANSCRIPTS_PASS 3")
	print("GSA_OTA_GEOPEDIA_PARK_SPRINT_PASS 2")
	print("GSA_OTA_GEOPEDIA_FLEET_REFERENCE_PASS 9")
	print("GSA_OTA_GEOPEDIA_CITY_DETOURS_PASS 4")
	print("GSA_OTA_GEOPEDIA_SAO_DATUM_NEWS_PASS 3")
	print("GSA_OTA_GEOPEDIA_HISTORICAL_MARKS_PASS 2")
	print("GSA_OTA_ORLA_TROPICA_TRANSCRIPTS_PASS 3")
	print("GSA_OTA_GEOPEDIA_DRAINAGE_FORECAST_PASS 5")
	print("GSA_OTA_STORY_GEOPEDIA_PASS")
	print("GSA_OTA_GEOPEDIA_FIELD_COVERAGE_PASS")
	print("GSA_OTA_GEOPEDIA_OVERLAP_PASS")
	print("GSA_OTA_GEOPEDIA_DRAINAGE_RAIN_PASS")
	quit(0)


# Immutable gsa-spec 2692a4e1ff13c31e7a83dafc731d33742b3cb0d3:
# fixtures/sao-datum-faction-catalog/0.1.0/catalog.json.
func _check_entry_rig(panel: Node, files: PackedStringArray, dirs: PackedStringArray) -> bool:
	var rig_reference: Dictionary = preload("res://campaign/original_entry_platform_camera_rigs.json").data
	if rig_reference.source.original_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" or rig_reference.cases.size() != 4:
		return _fail("Missing pinned entry rig reference")
	var counts: Array = []
	for row: Dictionary in rig_reference.cases:
		counts.append(int(row.expected_samples))
	if counts != [4,4,4,8] or rig_reference.cases[3].sensors[1].forward_body != [-1.0,0.0,0.0]:
		return _fail("Original entry rig samples or rear orientation changed")
	if not await _focus_by_keyboard("RelatedArticle"):
		return false
	await _key(KEY_ENTER)
	for pt: bool in [false, true]:
		if not await _check(panel, "Configurações Originais das Câmeras" if pt else "Original Entry Camera Rigs",
				"200 unidades" if pt else "200 units", "90 m", "8 para a scooter" if pt else "8 for the scooter",
				"−0,65 m" if pt else "−0.65 m"):
			return false
		if (not panel.get_node("Note").text.contains("Não instala equipamento" if pt else "does not install equipment")
				or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible
				or not root.get_visible_rect().grow(-8).encloses(panel.get_node("RelatedArticle").get_global_rect())
				or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://")):
			_fail("Camera rig reference changed state or exceeded viewport")
			return false
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("RelatedArticle"):
		return false
	await _key(KEY_ENTER)
	if not await _check(panel, "Consecutive Frame Overlap", "70%, 60%, and 50%", "larger footprint"):
		return false
	print("GSA_OTA_ORIGINAL_ENTRY_CAMERA_RIG_PASS 4 20 2")
	return true


func _check_lidar_material(panel: Node, files: PackedStringArray, dirs: PackedStringArray) -> bool:
	if FileAccess.get_sha256("res://campaign/original_lidar_material_response.json") != "52f1d17fd0ff9fc612a1a51400a4a93c3fcca9c19ae43033659dd9e84cc74299":
		return _fail("Original LiDAR material fixture differs from gsa-spec #270")
	var d: Dictionary = preload("res://campaign/original_lidar_material_response.json").data
	if d.scope != "original_simulation_parameters_not_empirical_material_measurements_or_mission_gate" \
			or d.materials.size() != 6 or d.probability_cases.size() != 11:
		return _fail("Original material scope changed")
	var mats := {}
	for m: Dictionary in d.materials:
		mats[m.id] = m
	for row: Dictionary in d.probability_cases:
		var probability := clampf(mats[row.material].normal_return_probability * maxf(d.constants.incidence_cosine_floor, clampf(absf(row.cos_incidence), 0.0, 1.0)) * clampf(row.residual_energy, 0.0, 1.0), 0.0, 1.0)
		if not is_equal_approx(probability, row.expected_probability):
			return _fail("Original material probability changed")
	for row: Dictionary in d.ranges:
		if not is_equal_approx(row.nominal_m * (d.constants.rain_range_factor if row.is_raining else 1.0), row.expected_m):
			return _fail("Original rain range changed")
	var energy := 1.0
	for step: float in d.vegetation_trace.expected_after_transmissions:
		energy *= mats.vegetation.transmission_factor
		if not is_equal_approx(energy, step):
			return _fail("Original vegetation transmission changed")
	if energy >= d.constants.minimum_residual_energy or not d.vegetation_trace.expected_stop_before_fourth:
		return _fail("Original residual energy boundary changed")
	if not await _focus_by_keyboard("LidarMaterialDiagnostic"):
		return false
	await _key(KEY_ENTER)
	for pt: bool in [false, true]:
		if not await _check(panel, "Resposta Original dos Materiais no LiDAR" if pt else "Original LiDAR Material Response",
				"80%/0%", "10%/70%", "50 m", "6,4%" if pt else "6.4%"):
			return false
		var examples: String = panel.get_node("Example").text
		var explanation: String = panel.get_node("Explanation").text
		for ratio: String in ["90%/0%", "70%/0%", "5%/0%", "60%/40%"]:
			if not examples.contains(ratio):
				return _fail("Missing original material ratio: " + ratio)
		if not explanation.contains("9%") or not explanation.contains("40 m") or not explanation.contains("2%"):
			return _fail("Original incidence/rain example missing")
		if (not panel.get_node("Note").text.contains("não medições de campo" if pt else "not field measurements")
				or panel.get_node("RelatedArticle").visible or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible
				or panel.get_node("Heading").text != "Geopédia · 4/27"
				or not root.get_visible_rect().grow(-8).encloses(panel.get_node("LidarMaterialDiagnostic").get_global_rect())
				or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://")):
			return _fail("LiDAR material diagnostic changed state or exceeded viewport")
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("LidarMaterialDiagnostic"):
		return false
	await _key(KEY_ENTER)
	if not panel.get_node("Forecast").visible or not panel.get_node("Note").text.contains("4 m, 7 m and 11 m"):
		return _fail("Could not return to original LiDAR multiple returns")
	print("GSA_OTA_ORIGINAL_LIDAR_MATERIAL_PASS 6 11 2")
	return true


func _check_rig_overlap(panel: Node, files: PackedStringArray, dirs: PackedStringArray) -> bool:
	if FileAccess.get_sha256("res://campaign/original_camera_rig_overlap_summary.json") != "4a5cb5df573d2908d792fc2b25030b4947e83e99978ab3e206425fc420f27ef9":
		return _fail("Original rig diagnostic fixture differs from pinned gsa-spec #269")
	var fixture: Dictionary = preload("res://campaign/original_camera_rig_overlap_summary.json").data
	if fixture.scope != "original_diagnostic_summary_not_mission_gate" or fixture.cases.size() != 6:
		return _fail("Original rig diagnostic scope changed")
	for row: Dictionary in fixture.cases:
		var footprints: Array = row.footprints_enu_m
		var measured := 0
		var absent := 0
		var sum := 0.0
		var passes := true
		for i in range(1, footprints.size()):
			var a = footprints[i-1]
			var b = footprints[i]
			if a == null or b == null:
				absent += 1
				if row.expected_pair_overlap[i-1] != null:
					return _fail("Missing pair must not become measured zero")
				continue
			var area := maxf(0.0, minf(a[2], b[2]) - maxf(a[0], b[0])) * maxf(0.0, minf(a[3], b[3]) - maxf(a[1], b[1]))
			var denom := maxf((a[2]-a[0])*(a[3]-a[1]), (b[2]-b[0])*(b[3]-b[1]))
			var overlap := area / denom
			if not is_equal_approx(overlap, row.expected_pair_overlap[i-1]):
				return _fail("Original prepared pair overlap changed")
			measured += 1
			sum += overlap
			passes = passes and overlap >= fixture.minimum_overlap
		if not is_equal_approx(sum / measured if measured > 0 else 0.0, row.expected_original_mean) \
				or (measured > 0 and passes) != row.expected_original_summary_pass or absent != row.expected_missing_pair_count:
			return _fail("Original per-sensor diagnostic changed")
	if not await _focus_by_keyboard("RigOverlapDiagnostic"):
		return false
	await _key(KEY_ENTER)
	for pt: bool in [false, true]:
		if not await _check(panel, "Diagnóstico Original de Sobreposição" if pt else "Original Rig Overlap Diagnostic",
				"90% / 60%", "90% / 50%", "90% / ausente" if pt else "90% / missing", "0%"):
			return false
		var examples: String = panel.get_node("Example").text
		var explanation: String = panel.get_node("Explanation").text
		if not examples.contains("média 75%, passa" if pt else "mean 75%, passes") \
				or not examples.contains("média 70%, falha" if pt else "mean 70%, fails") \
				or not explanation.contains("evidência é incompleta" if pt else "evidence is incomplete"):
			return _fail("The diagnostic must distinguish mean, pair failure and incomplete evidence")
		if (not panel.get_node("Note").text.contains("não aprova missão" if pt else "not mission acceptance")
				or panel.get_node("RelatedArticle").visible or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible
				or panel.get_node("Heading").text != "Geopédia · 5/27"
				or not root.get_visible_rect().grow(-8).encloses(panel.get_node("RigOverlapDiagnostic").get_global_rect())
				or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://")):
			return _fail("Overlap diagnostic changed state or exceeded viewport")
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("RigOverlapDiagnostic"):
		return false
	await _key(KEY_ENTER)
	if not await _check(panel, "Consecutive Frame Overlap", "70%, 60%, and 50%", "larger footprint"):
		return false
	print("GSA_OTA_ORIGINAL_RIG_OVERLAP_PASS 6 2")
	return true


func _check_faction_catalog(panel: Node, locale: String) -> bool:
	var path := "res://tests/fixtures/sao-datum-faction-catalog.json"
	if FileAccess.get_sha256(path) != "fabe298c3a347594a7bb00a783ecf379076f11dcb4a75ec9d34d10b7e563a91f":
		return _fail("Shared faction catalog differs from its pinned source")
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var permission: Dictionary = record.neighborhood_permission
	if permission.id != "neighborhood_association" or permission.faction \
			or permission.scope != "applicable_contract_and_territory":
		return _fail("Neighborhood permission must be separate and contract-specific")
	var expected := PackedStringArray()
	for entry: Dictionary in record.factions:
		expected.append(entry.name[locale])
	var listed: String = panel.get_node("Example").text
	var explanation: String = panel.get_node("Explanation").text
	if expected.size() != 5 or listed.split(" · ", false) != expected:
		return _fail("Faction names or order differ from shared catalog: " + locale)
	var permission_words := ["neighborhood association is not a faction", "relevant contract"] \
			if locale == "en-US" else ["associação do bairro não é uma facção", "contrato correspondente"]
	for words: String in permission_words:
		if not explanation.contains(words):
			return _fail("Faction panel lost the legitimate permission contact: " + locale)
	return true


func _check(panel: Node, title: String, one: String, two: String, three := "", four := "",
		allow_capture := true) -> bool:
	var text: String = panel.get_node("Example").text + " " + panel.get_node("Explanation").text
	if panel.get_node("Card").text != title or not text.contains(one) or not text.contains(two) \
			or (not three.is_empty() and not text.contains(three)) \
			or (not four.is_empty() and not text.contains(four)):
		return _fail("Wrong Geopédia copy or calculated values: " + title + ": " + text)
	for name: String in ["Heading", "Card", "Example", "Explanation", "Note", "Back",
			"Navigation/Previous", "Navigation/Next", "Navigation/Language"]:
		var item: Control = panel.get_node(name)
		if not root.get_visible_rect().grow(-12).encloses(item.get_global_rect()):
			return _fail("Geopédia %s panel %s outside viewport: %s vs %s" % [title, name, item.get_global_rect(), root.get_visible_rect()])
	var capture := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
	if allow_capture and not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(capture.path_join(title.validate_filename() + ".png")) != OK:
			return _fail("Could not capture Geopédia panel")
	return true


func _check_rmse_archive(panel: VBoxContainer, files: PackedStringArray, dirs: PackedStringArray) -> bool:
	var record: Dictionary = RmseCatalog.data
	var article: Dictionary = record.article
	var capture := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
	var forecast := panel.get_node("Forecast") as Button
	var result := panel.get_node("ForecastResult") as Label
	if record.scope != "original_reference_not_mission_gate" or record.source.original_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4":
		return _fail("Original RMSE provenance changed")
	if not await _focus_by_keyboard("Forecast"):
		return false
	await _key(KEY_ENTER)
	for locale in ["en-US", "pt-BR"]:
		var pt: bool = locale == "pt-BR"
		var before_title: String = panel.get_node("Card").text
		var before_button: String = forecast.text
		var before_result: String = result.text
		if not forecast.visible or not result.visible or before_result.is_empty() or not await _focus_by_keyboard("RelatedArticle"):
			return _fail("The original width practice should be usable before reading")
		await _key(KEY_ENTER)
		if not await _check(panel, article.title[locale], article.example[locale], article.unit_effect[locale],
				article.model_limit[locale], "", false):
			return false
		var note: String = panel.get_node("Note").text
		if forecast.visible or result.visible or not note.contains("Não calcula resultado" if pt else "No survey result") \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("RelatedArticle").get_global_rect()):
			return _fail("The RMSE archive exposed a live survey control or overflowed")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var filename := "rmse-archive-pt.png" if pt else "rmse-archive-en.png"
			if root.get_texture().get_image().save_png(capture.path_join(filename)) != OK:
				return _fail("Could not save the native RMSE review image")
		if not await _focus_by_keyboard("RelatedArticle"):
			return false
		await _key(KEY_ENTER)
		if panel.get_node("Card").text != before_title or forecast.text != before_button \
				or result.text != before_result or not forecast.visible or not result.visible:
			return _fail("Returning from the archive changed the active width example")
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
		return _fail("The RMSE archive changed player files")
	print("GSA_OTA_GEOPEDIA_RMSE_ARCHIVE_PASS 2")
	return true


func _check_imu_archive(panel: VBoxContainer, files: PackedStringArray, dirs: PackedStringArray) -> bool:
	var receipt: Dictionary = ImuCatalog.data
	var article: Dictionary = receipt.article
	var dmi: Dictionary = DmiCatalog.data.article
	var capture := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
	if receipt.scope != "original_reference_not_mission_gate" \
			or receipt.source.original_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4":
		return _fail("The IMU article lost the original reference scope")
	if not await _focus_by_keyboard("Forecast"):
		return false
	await _key(KEY_ENTER)
	for locale in ["en-US", "pt-BR"]:
		var pt: bool = locale == "pt-BR"
		if not await _check(panel, dmi.title[locale], dmi.example[locale], dmi.unit_effect[locale], dmi.model_limit[locale], "", false):
			return false
		if not await _focus_by_keyboard("RelatedArticle"):
			return false
		await _key(KEY_ENTER)
		if not await _check(panel, article.title[locale], article.example[locale], article.unit_effect[locale],
				article.model_limit[locale], "", false):
			return false
		var note: String = panel.get_node("Note").text
		if not note.contains("não aplica calibração" if pt else "does not apply calibration") \
				or panel.get_node("ForecastResult").visible \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("RelatedArticle").get_global_rect()):
			return _fail("IMU archive opens no survey action and must fit the display")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var file := "imu-archive-pt.png" if pt else "imu-archive-en.png"
			if root.get_texture().get_image().save_png(capture.path_join(file)) != OK:
				return _fail("Could not capture the IMU archive")
		if not await _focus_by_keyboard("RelatedArticle"):
			return false
		await _key(KEY_ENTER)
		if not await _check(panel, dmi.title[locale], dmi.example[locale], dmi.unit_effect[locale], dmi.model_limit[locale], "", false):
			return false
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("Forecast"):
		return false
	await _key(KEY_ENTER)
	if not await _check(panel, "Camera mount history", "24.999 s", "−0.35 m", "+0.25 m", "0.60 m", false):
		return false
	if files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
		return _fail("Reading IMU or DMI changed player files")
	print("GSA_OTA_GEOPEDIA_IMU_ARCHIVE_PASS 2")
	return true


func _check_original_sidewalk_summary(panel: VBoxContainer, files: PackedStringArray, dirs: PackedStringArray) -> bool:
	var button := panel.get_node("RelatedArticle") as Button
	var capture := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
	var saved := Hist03Briefing.data as Dictionary
	if saved.mission != "HIST-03" or saved.scope != "original_localized_briefing_only" \
			or saved.original_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4":
		return _fail("Sidewalk briefing provenance changed")
	for locale in ["en-US", "pt-BR"]:
		var pt: bool = locale == "pt-BR"
		var voice: String = Hist03Voices.data.beats[0].text[locale]
		var second: String = Hist03Voices.data.beats[1].text[locale]
		var earned: String = Hist03Voices.data.beats[4].text[locale]
		var title := "HIST-03 · Calçada acessível" if pt else "HIST-03 · Accessible sidewalk"
		if not await _check(panel, title, voice, second, "", "", false):
			return false
		if not await _focus_by_keyboard("RelatedArticle"):
			return false
		await _key(KEY_ENTER)
		var receipt: Dictionary = saved.locales[locale]
		if not await _check(panel, receipt.title, receipt.summary, receipt.summary, "", "", false):
			return false
		var note: String = panel.get_node("Note").text
		var body: String = panel.get_node("Example").text + panel.get_node("Explanation").text
		if body != receipt.summary or body.contains(earned) \
				or not note.contains("Não inicia o HIST-03" if pt else "does not start HIST-03") \
				or panel.get_node("Heading").text != "Geopédia · 20/27" \
				or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible \
				or not root.get_visible_rect().grow(-12).encloses(button.get_global_rect()):
			return _fail("Sidewalk summary must fit and leave the delivery gate untouched")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var expected := "sidewalk-summary-pt.png" if pt else "sidewalk-summary-en.png"
			if root.get_texture().get_image().save_png(capture.path_join(expected)) != OK:
				return _fail("Could not preserve the localized Sidewalk receipt")
		if not await _focus_by_keyboard("RelatedArticle"):
			return false
		await _key(KEY_ENTER)
		if not await _check(panel, title, voice, second, "", "", false):
			return false
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
		return _fail("Reading the Sidewalk summary writes player files")
	print("GSA_OTA_HIST03_ORIGINAL_LOCAL_SUMMARY_PASS 2")
	return true


func _check_hist02_briefing(panel: VBoxContainer) -> bool:
	const SUMMARY = preload("res://campaign/hist02_original_briefing.json")
	const WITNESS = preload("res://campaign/hist02_original_voices.json")
	var names := [["Engineer Arnaldo", "Dona Clara"], ["Engenheiro Arnaldo", "Dona Clara"]]
	var files := DirAccess.get_files_at("user://")
	var directories := DirAccess.get_directories_at("user://")
	if not await _focus_by_keyboard("RelatedArticle"):
		return false
	await _key(KEY_ENTER)
	for language in 2:
		var locale: String = ["en-US", "pt-BR"][language]
		var visible_text: String = panel.get_node("Example").text + "\n" + panel.get_node("Explanation").text
		var note: Label = panel.get_node("Note")
		var card: Label = panel.get_node("Card")
		var expected: Array[String] = []
		for i in 3:
			expected.append("%s: %s" % [names[language][int(i == 1)], WITNESS.data.beats[i].text[locale]])
		var summary := panel.get_node("ContractSummary") as Label
		if not summary.visible or summary.text != SUMMARY.data.locales[locale].summary \
				or not root.get_visible_rect().grow(-12).encloses(summary.get_global_rect()) \
				or visible_text != "\n".join(expected) or not card.text.begins_with(["Lost storm drains", "Bueiros Perdidos"][language]) \
				or not note.text.contains(["three hours", "três horas"][language]) \
				or panel.get_node("Forecast").visible or panel.get_node("ForecastResult").visible \
				or not root.get_visible_rect().grow(-12).encloses(panel.get_node("RelatedArticle").get_global_rect()) \
				or not root.get_visible_rect().grow(-12).encloses(note.get_global_rect()) \
				or files != DirAccess.get_files_at("user://") or directories != DirAccess.get_directories_at("user://"):
			_fail("Original drainage preview must show only the three ungated cues")
			return false
		var render := OS.get_environment("GSA_OTA_GEOPEDIA_SCREEN")
		if not render.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(render.path_join(["hist02-brief-en.png", "hist02-brief-pt.png"][language])) != OK:
				_fail("Could not record the drainage briefing")
				return false
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("RelatedArticle"):
		return false
	await _key(KEY_ENTER)
	if panel.get_node("ContractSummary").visible or not panel.get_node("ForecastResult").visible \
			or not panel.get_node("ForecastResult").text.begins_with("00:59: Before rain"):
		_fail("The original example clock must retain its selected instant")
		return false
	print("GSA_OTA_ORIGINAL_HIST02_BRIEFING_PASS 3 2")
	print("GSA_OTA_HIST02_ORIGINAL_LOCAL_SUMMARY_PASS 2")
	return true


func _check_mentor_response_archive(panel: Node, files: PackedStringArray, dirs: PackedStringArray, render: String) -> bool:
	var result: Label = panel.get_node("ForecastResult")
	var responses: Dictionary = preload("res://campaign/original_campaign_response_voices.json").data
	var commissioners: Dictionary = preload("res://campaign/original_campaign_commissioners.json").data
	if commissioners.version != "0.1.0" or commissioners.scope != "original_playable_city_commissioner_and_authored_speaker_reference_only" or commissioners.missions.size() != 11:
		_fail("Original commissioner archive changed")
		return false
	if responses.version != "0.1.1" or responses.scope != "original_recording_cues_not_live_failure_or_variant_state" or responses.missions.size() != 11:
		_fail("Original campaign response archive changed")
		return false
	if not await _focus_by_keyboard("RelatedArticle"):
		return false
	await _key(KEY_ENTER)
	for locale: String in ["en-US", "pt-BR"]:
		var response_pt := locale == "pt-BR"
		for i in 11:
			var response_row: Dictionary = responses.missions[i]
			var client_row: Dictionary = commissioners.missions[i]
			var client_names := {"city_hall": "Prefeitura" if response_pt else "City Hall", "university": "Universidade" if response_pt else "University"}
			var speaker_names := {"dona_clara": "Dona Clara", "eng_arnaldo": "Engenheiro Arnaldo" if response_pt else "Engineer Arnaldo", "inspetora_bia": "Inspetora Bia" if response_pt else "Inspector Bia", "mestre_bastos": "Mestre Bastos"}
			var expected_client := "university" if i in [2, 5, 6] else "city_hall"
			if client_row.mission_id != response_row.mission_id or client_row.client_id != expected_client or client_row.proposal_speaker_id != client_row.delivery_speaker_id or client_row.preparation_speaker_id != "dona_clara" or client_row.technical_discovery_speaker_id != "eng_arnaldo" or client_row.correction_speaker_id != "inspetora_bia":
				_fail("Authoritative client or authored speaker assignment changed")
				return false
			var client_title := ("Contratante: %s · Proposta/entrega: %s" if response_pt else "Client: %s · Proposal/delivery: %s") % [client_names[client_row.client_id], speaker_names[client_row.proposal_speaker_id]]
			var response_names := ["Inspetora Bia" if response_pt else "Inspector Bia", "Engenheiro Arnaldo" if response_pt else "Engineer Arnaldo", "Dona Clara"]
			var response_lines: Array[String] = []
			var slug: String = response_row.mission_id.to_lower().replace("-", "_")
			var ids := [slug + "_on_fail_" + slug, slug + "_on_rework_" + slug, slug + "_calm_calm_intro"]
			for j in 3:
				if response_row.cues[j].id != ids[j]:
					_fail("Original generated recording identity changed")
					return false
				response_lines.append("%s: %s" % [response_names[j], response_row.cues[j].text[locale]])
			var response_title := "%s · %s" % [response_row.mission_id, "Respostas originais da missão" if response_pt else "Original mission responses"]
			if not await _check(panel, response_title, response_lines[0], response_lines[1], response_lines[2], "", false):
				return false
			if panel.get_node("Example").text != response_lines[0] \
					or panel.get_node("Explanation").text != "%s\n\n%s" % [response_lines[1], response_lines[2]] \
					or not panel.get_node("Note").text.contains("não é o estado atual" if response_pt else "not live mission status") \
					or not panel.get_node("Note").text.begins_with(client_title+"\n") \
					or not panel.get_node("Forecast").text.ends_with("(%d/11)" % (i+1)) \
					or result.visible or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
				_fail("Response preview order, scope, or save boundary changed")
				return false
			for control in ["Note", "Forecast", "RelatedArticle"]:
				if not root.get_visible_rect().grow(-12).encloses(panel.get_node(control).get_global_rect()):
					_fail("Response preview outside viewport")
					return false
			if i == 3 and not render.is_empty() and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(render.path_join("mentor-responses-" + ("pt" if response_pt else "en") + ".png")) != OK:
					_fail("Could not record the mission responses")
					return false
			if not await _focus_by_keyboard("Forecast"):
				return false
			await _key(KEY_ENTER)
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("RelatedArticle"):
		return false
	await _key(KEY_ENTER)
	if panel.get_node("Forecast").visible or not panel.get_node("Card").text.contains("São Datum campaign voices"):
		_fail("Could not return to the original mentor archive")
		return false
	print("GSA_OTA_ORIGINAL_CAMPAIGN_RESPONSES_PASS 33 2")
	print("GSA_OTA_ORIGINAL_CAMPAIGN_RECORDING_IDS_PASS 33")
	print("GSA_OTA_ORIGINAL_CAMPAIGN_COMMISSIONERS_PASS 11 2")
	return await _check_chapter_archive(panel, files, dirs, render)


func _check_chapter_archive(panel: Node, files: PackedStringArray, dirs: PackedStringArray, render: String) -> bool:
	var chapters: Dictionary = preload("res://campaign/original_campaign_cutscenes.json").data
	if chapters.version != "0.1.0" or chapters.scope != "original_cutscene_recording_metadata_not_live_completion" or chapters.missions.size() != 11:
		_fail("Original chapter archive changed")
		return false
	if not await _focus_by_keyboard("ChapterRecording"):
		return false
	await _key(KEY_ENTER)
	var durations := [30, 35, 35, 45, 50, 50, 55, 60, 65, 70, 90]
	for locale: String in ["en-US", "pt-BR"]:
		var pt := locale == "pt-BR"
		for i in 11:
			var row: Dictionary = chapters.missions[i]
			var mission := "HIST-%02d" % (i+1)
			var act := 1 if i<4 else (2 if i<9 else 3)
			if row.mission_id != mission or row.program_id != mission or row.speaker_id != "narrator" or row.id != "cut_" + mission.to_lower().replace("-", "_") or row.act != act or row.fallback_seconds != durations[i] or not row.skippable:
				_fail("Chapter metadata changed")
				return false
			var title: String = "%s · %s" % [mission, "Gravação original do capítulo" if pt else "Original chapter recording"]
			var line: String = "%s: %s" % ["Narrador" if pt else "Narrator", row.text[locale]]
			var metadata: String = ("Ato %d · Duração original de reserva: %d s · Pode ser pulada" if pt else "Act %d · Original fallback: %d s · Skippable") % [act, durations[i]]
			if not await _check(panel, title, line, metadata, "", "", false):
				return false
			if panel.get_node("Example").text != line or panel.get_node("Explanation").text != metadata or not panel.get_node("Note").text.contains("Apenas metadados" if pt else "metadata only") or not panel.get_node("Forecast").text.ends_with("(%d/11)" % (i+1)) or panel.get_node("RelatedArticle").visible or panel.get_node("ForecastResult").visible or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
				_fail("Chapter archive altered text, order or save state")
				return false
			for control in ["Note", "Forecast", "ChapterRecording"]:
				if not root.get_visible_rect().grow(-12).encloses(panel.get_node(control).get_global_rect()):
					_fail("Chapter preview outside viewport")
					return false
			if i == 10 and not render.is_empty() and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(render.path_join("chapter-recording-" + ("pt" if pt else "en") + ".png")) != OK:
					_fail("Could not record chapter archive")
					return false
			if not await _focus_by_keyboard("Forecast"):
				return false
			await _key(KEY_ENTER)
		if not await _focus_by_keyboard("Language"):
			return false
		await _key(KEY_ENTER)
	if not await _focus_by_keyboard("ChapterRecording"):
		return false
	await _key(KEY_ENTER)
	if panel.get_node("Forecast").visible or not panel.get_node("RelatedArticle").visible or not panel.get_node("Card").text.contains("São Datum campaign voices"):
		_fail("Could not return to original voices from chapter archive")
		return false
	print("GSA_OTA_ORIGINAL_CHAPTER_CUTSCENES_PASS 11 2")
	return true


func _tabs_to(name: String, count: int) -> bool:
	for i in count:
		await _key(KEY_TAB)
	var focus := root.gui_get_focus_owner()
	return (focus != null and String(focus.name) == name) or _fail("Expected tab stop %s, got %s" % [name, focus.name if focus != null else "none"])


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



func _focus_by_keyboard(target: String) -> bool:
	for i in 8:
		var owner := root.gui_get_focus_owner()
		if owner != null and String(owner.name) == target:
			return true
		await _key(KEY_TAB)
	return _fail("No keyboard focus for " + target)

func _dock_quote(panel: Control, locale: String, disclaimer: String) -> bool:
	var note := panel.get_node("Note") as Label
	if PortForemanCatalog.data.cue.speaker_id != "mestre_bastos" or not note.visible \
			or not ("Mestre Bastos" in note.text and disclaimer in note.text
				and PortForemanCatalog.data.cue.text[locale] in note.text) \
			or not root.get_visible_rect().encloses(note.get_global_rect()):
		_fail("Original dock dialogue changed or does not fit for " + locale)
		return false
	return true
