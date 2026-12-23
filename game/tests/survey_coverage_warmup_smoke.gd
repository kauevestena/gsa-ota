extends SceneTree
const Card = preload("res://street/survey_status_card.gd")
const INITIAL := "Capture from distinct viewpoints.\nA □□□□  B □□□□  C □□□□  ·  0/12 m²  ·  RMSE —  ·  0 Coords\nSurvey the three panels.\nC  Capture    Q  QC    Enter  Deliver"

func _initialize() -> void:
	_run.call_deferred()

func _count_workers() -> int:
	var n := 0
	for c: Node in root.get_children(): n += 1 if c is Card.CoverageGlyphPreparation else 0
	return n

func _run() -> void:
	var hud := Card.new()
	root.add_child(hud)
	var original := hud._lines[1].get_theme_font_size("font_size")
	hud._lines[1].add_theme_font_size_override("font_size", original+1)
	hud.prepare_coverage_font()
	await process_frame
	if _count_workers()!=0 or Card._prepared_font:
		_fail("Custom font size unexpectedly scheduled work"); return
	hud._lines[1].add_theme_font_size_override("font_size", original)
	hud.layout_direction=Control.LAYOUT_DIRECTION_RTL
	hud.prepare_coverage_font()
	await process_frame
	if _count_workers()!=0 or Card._prepared_font:
		_fail("RTL label unexpectedly scheduled work"); return
	hud.layout_direction=Control.LAYOUT_DIRECTION_LTR
	if OS.get_processor_count()<4:
		hud.prepare_coverage_font()
		await process_frame
		if Card._prepared_font or _count_workers()!=0: _fail("Constrained CPU path scheduled work"); return
		print("GSA_OTA_SURVEY_COVERAGE_WARMUP_LOW_CPU_PASS")
		print("GSA_OTA_SURVEY_COVERAGE_WARMUP_PASS")
		quit()
		return
	hud.prepare_coverage_font()
	hud.prepare_coverage_font()
	hud.show_status(INITIAL)
	if hud.text!=INITIAL or not Card._prepared_font:
		_fail("Immediate prompt dropped a line or failed to schedule"); return
	hud.queue_free()
	for i in 160:
		await process_frame
		if _count_workers()==0:
			break
		OS.delay_msec(1)
	if _count_workers()!=0:
		_fail("Worker survived removal of the originating HUD"); return
	var revisit := Card.new()
	root.add_child(revisit)
	revisit.prepare_coverage_font()
	revisit.show_status(INITIAL)
	await process_frame
	if revisit.text!=INITIAL or _count_workers()!=0:
		_fail("Revisit lost its normal prompt or enqueued another worker"); return
	revisit.queue_free()
	await process_frame
	if not await _check_prepared_row():
		return
	print("GSA_OTA_HUD_EMPTY_ROW_PREPARED_PASS 2")
	print("GSA_OTA_SURVEY_COVERAGE_WARMUP_PASS")
	quit()


func _wait_for_worker() -> bool:
	await process_frame
	for i in 300:
		if _count_workers() == 0:
			return true
		OS.delay_msec(1)
		await process_frame
	_fail("The existing low-priority preparation worker did not finish")
	return false


func _check_prepared_row() -> bool:
	var prior_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en_US")
	Card.CoverageLine._invalidate_seed()
	Card._prepared_font = false
	var english := Card.new()
	root.add_child(english)
	english.prepare_coverage_font()
	if not await _wait_for_worker():
		return false
	var row := INITIAL.split("\n")[1]
	if Card.CoverageLine._resume_seed_row != row or Card.CoverageLine._resume_seed.size() != 4:
		_fail("Stock English worker did not offer the one complete empty row")
		return false
	english.show_status(INITIAL)
	if not _check_first_panels(english):
		return false
	var prepared_runs = english._coverage._active.duplicate(true)
	var measurements = [english._coverage._measured, english._coverage._ascent, english.text]
	Card.CoverageLine._invalidate_seed()
	var direct := Card.new()
	root.add_child(direct)
	direct.show_status(INITIAL)
	if prepared_runs != direct._coverage._active or measurements != [
			direct._coverage._measured, direct._coverage._ascent, direct.text]:
		_fail("Prepared glyphs, widths, bearings, full text or baselines changed")
		return false
	english.queue_free()
	direct.queue_free()
	await process_frame

	TranslationServer.set_locale("pt_BR")
	Card.CoverageLine._invalidate_seed()
	Card._prepared_font = false
	var portuguese := Card.new()
	root.add_child(portuguese)
	portuguese.prepare_coverage_font()
	if not await _wait_for_worker():
		return false
	if not Card.CoverageLine._resume_seed.is_empty() or Card.CoverageLine._resume_filled_face.is_valid():
		_fail("Non-English stock locale incorrectly consumed the English prepared row")
		return false
	portuguese.show_status(INITIAL)
	if portuguese.text != INITIAL:
		_fail("The non-English fallback lost the real status text")
		return false
	portuguese.queue_free()
	TranslationServer.set_locale(prior_locale)
	await process_frame
	return true


# All supported first-filled panel patterns must preserve the complete
# TextServer glyph record, bearings and metrics. Mixed filled-first
# patterns and other platform/font stacks retain the ordinary path.
func _check_first_panels(card: Card) -> bool:
	var coverage=card._coverage
	var font: Font=card._lines[1].get_theme_font("font")
	var server:=TextServerManager.get_primary_interface()
	var filled: RID=coverage._resume_filled_face
	var open: RID=coverage._pieces["C □□□□"][0][2].font_rid
	var base:=font.get_rids()
	var supported:=OS.has_feature("linux") and base.size()==1 and server.has(open) and filled.is_valid() and server.has(filled) \
		and server.font_get_name(base[0])=="Open Sans SemiBold" and server.font_get_name(open)=="Carlito" \
		and server.font_get_name(filled)=="DejaVu Sans" and font.get_opentype_features().is_empty()
	var checks:=0
	for panel: String in ["A","B","C"]:
		for mask in 16:
			var cells:=""
			for bit in 4:
				cells+="■" if mask & (1 << bit) else "□"
			var part:=panel+" "+cells+("" if panel=="C" else "  ")
			var actual: Array=coverage._first_open_led(part,font,server)
			var allowed: bool=cells.contains("■") and (cells[0]=="□" or cells=="■■■■")
			if not allowed or not supported:
				if not actual.is_empty():
					_fail("Unexpected first-panel shortcut outside the validated fallback stack")
					return false
			else:
				var reference: TextLine=coverage._shape(part,font)
				var expected: Array=coverage._read_shaped(server,reference.get_rid())
				if actual!=expected:
					_fail("First-panel glyph or metric mismatch: "+part)
					return false
			checks+=int(allowed)
	if checks!=24:
		_fail("Unexpected count of first panel patterns")
		return false
	print("GSA_OTA_HUD_FIRST_PANEL_RUN_PASS 24")
	return true

func _fail(s: String) -> void:
	push_error(s)
	quit(1)
