extends SceneTree

const Card = preload("res://street/survey_status_card.gd")
const EMPTY_CELLS := "A □□□□  B □□□□  C □□□□  ·  0/12 m²  ·  RMSE —  ·  0 Coords"
const PARTIAL_CELLS := "A □□■■  B ■■□□  C □□■■  ·  6/12 m²  ·  RMSE —  ·  0 Coords"
const PAID_CELLS := "A ■■■■  B ■■■■  C ■■■■  ·  12/12 m²  ·  RMSE 0.030 m  ·  400 Coords"
const FOREIGN := "Résultats du levé · 6 m²"
const SHORT := "QA complete
Area 12/12
Ready to deliver
Enter  Deliver"
const EXTENDED := "A
B
C
D
E"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var leaf := Control.new()
	root.add_child(leaf)
	leaf.size = Vector2(960,540)
	var actual := Card.new()
	leaf.add_child(actual)
	var oracle := Label.new()
	oracle.add_theme_font_size_override("font_size",15)
	oracle.add_theme_color_override("font_color",Color("#eee8d8"))
	oracle.add_theme_stylebox_override("normal",actual._plate)
	leaf.add_child(oracle)
	oracle.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	for dimensions in [Vector2(960.0,540.0),Vector2(1280.0,720.0),Vector2(704.0,396.0)]:
		leaf.size = dimensions
		for message in [SHORT,EXTENDED,SHORT,SHORT]:
			var reverse: bool = message==SHORT and actual.text==SHORT and not actual.is_layout_rtl()
			actual.layout_direction = Control.LAYOUT_DIRECTION_RTL if reverse else Control.LAYOUT_DIRECTION_LTR
			oracle.layout_direction = actual.layout_direction
			actual.show_status(message)
			await process_frame
			oracle.text = message
			var measured := oracle.get_combined_minimum_size()
			oracle.offset_left = 16.0
			oracle.offset_right = 16.0+measured.x
			oracle.offset_top = -12.0-measured.y
			oracle.offset_bottom = -12.0
			await process_frame
			assert(actual.text==oracle.text)
			assert(actual.position.is_equal_approx(oracle.position) and actual.size.is_equal_approx(oracle.size))
			var fallback := actual._fallback
			assert((fallback != null and fallback.visible)==(reverse or message==EXTENDED))
			print("HUD_LAYOUT ",dimensions," ",reverse," ",message==EXTENDED," ",actual.position," ",actual.size)
	# A glyph cache must not change the accepted panel dimensions or the
	# status string, nor take over unsupported translations or RTL.
	actual.layout_direction = Control.LAYOUT_DIRECTION_LTR
	oracle.layout_direction = Control.LAYOUT_DIRECTION_LTR
	for row: String in [EMPTY_CELLS, PARTIAL_CELLS, PAID_CELLS, FOREIGN]:
		var status := "Survey status\n%s\nReady\nC  Capture" % row
		actual.show_status(status)
		oracle.text = status
		await process_frame
		assert(actual.text == status)
		assert(actual.size.is_equal_approx(oracle.get_combined_minimum_size()))
		assert(actual._coverage.visible == (row != FOREIGN and DisplayServer.accessibility_screen_reader_active() <= 0))
		if actual._coverage.visible:
			assert(actual._coverage.accessibility_name == row)
	actual._lines[1].add_theme_constant_override("outline_size", 1)
	var custom := "Survey status\n%s\nReady\nC  Capture" % EMPTY_CELLS
	actual.show_status(custom)
	assert(not actual._coverage.visible and actual._lines[1].text == EMPTY_CELLS)
	actual._lines[1].remove_theme_constant_override("outline_size")
	actual.layout_direction = Control.LAYOUT_DIRECTION_RTL
	await process_frame
	await process_frame
	assert(actual._fallback.visible and not actual._coverage.visible and actual._fallback.text == custom)
	actual.layout_direction = Control.LAYOUT_DIRECTION_LTR
	await process_frame
	await process_frame
	var last := ""
	for index in 68:
		last = EMPTY_CELLS.replace("RMSE —", "RMSE 0.%03d m" % index)
		actual.show_status("Survey status\n%s\nReady\nC  Capture" % last)
	assert(actual._coverage._pieces.size() <= 64)
	assert(not actual._coverage.visible and actual._lines[1].text == last)
	leaf.queue_free()
	await process_frame
	await _review_coverage_reentry()
	await _review_shared_panel_glyphs()
	print("GSA_OTA_SURVEY_COVERAGE_GLYPH_LAYOUT_PASS")
	print("GSA_OTA_SURVEY_STATUS_LAYOUT_PASS")
	quit()



func _review_coverage_reentry() -> void:
	# This check exercises the optional drawing path only in a normal
	# non-screen-reader session; the checks above cover its fallback.
	if DisplayServer.accessibility_screen_reader_active() > 0:
		return
	var text := "Survey status\n%s\nReady\nC  Capture" % PAID_CELLS
	var first := Card.new()
	root.add_child(first)
	first.show_status(text)
	var expected_size := first.size
	var font: Font = first._lines[1].get_theme_font("font")
	var server := TextServerManager.get_primary_interface()
	assert(first._coverage._seed_is_current(PAID_CELLS, font, server))
	var ids: Array[RID] = first._coverage._resume_seed_rids.duplicate()
	first.queue_free()
	await process_frame
	var second := Card.new()
	root.add_child(second)
	assert(second._coverage._seed_is_current(PAID_CELLS, font, server))
	second.show_status(text)
	assert(second.size == expected_size and second.text == text)
	assert(second._coverage.accessibility_name == PAID_CELLS)
	font.emit_changed()
	assert(not second._coverage._seed_is_current(PAID_CELLS, font, server))
	second.queue_free()
	await process_frame

	var refreshed := Card.new()
	root.add_child(refreshed)
	refreshed.show_status(text)
	assert(refreshed._coverage._seed_is_current(PAID_CELLS, font, server))
	ids = refreshed._coverage._resume_seed_rids.duplicate()
	refreshed.queue_free()
	await process_frame
	# Some platforms have all the glyphs in the bundled font; others
	# supply the squares from a TextServer system fallback.
	var own := font.get_rids()
	if ids.any(func(rid: RID) -> bool: return rid not in own):
		server.font_clear_system_fallback_cache()
		if ids.any(func(rid: RID) -> bool: return not server.has(rid)):
			var third := Card.new()
			root.add_child(third)
			assert(not third._coverage._seed_is_current(PAID_CELLS, font, server))
			third.show_status(text)
			assert(third._coverage._seed_is_current(PAID_CELLS, font, server))
			assert(third.size == expected_size and third._coverage.accessibility_name == PAID_CELLS)
			third.queue_free()
			await process_frame
	print("GSA_OTA_SURVEY_COVERAGE_REENTRY_PASS")

func _review_shared_panel_glyphs() -> void:
	if DisplayServer.accessibility_screen_reader_active() > 0:
		return
	var card := Card.new()
	root.add_child(card)
	var message := "Survey status\n%s\nReady\nC  Capture" % EMPTY_CELLS
	card.show_status(message)
	var coverage := card._coverage
	var font: Font = card._lines[1].get_theme_font("font")
	var server := TextServerManager.get_primary_interface()
	assert(not coverage._seen_filled_row)
	# The first nonempty survey row keeps the established layout path.
	# Later rows may reuse it; reset must not retain that eligibility.
	var first_row := EMPTY_CELLS.replace("C □□□□", "C □□□■")
	card.show_status("Survey status\n%s\nReady\nC  Capture" % first_row)
	assert(coverage._seen_filled_row and coverage.accessibility_name == first_row)
	coverage.reset()
	assert(not coverage._seen_filled_row)
	assert(coverage.set_row(EMPTY_CELLS, card._lines[1]) != Vector2.ZERO)
	var seeded := coverage._pieces.duplicate()
	var glyph_check := func(g: Dictionary) -> Array:
		return [g.font_rid, g.index, g.advance, g.offset, g.repeat, g.font_size]
	for pair: String in ["AB", "AC", "BA", "BC", "CA", "CB"]:
		var from := pair[0]
		var to := pair[1]
		for mask in 16:
			var squares := ""
			for bit in 4:
				squares += "□■"[(mask >> bit) & 1]
			var peer := from + " " + squares + ("" if from == "C" else "  ")
			var requested := to + " " + squares + ("" if to == "C" else "  ")
			var peer_line: TextLine = coverage._shape(peer, font)
			var stock_line: TextLine = coverage._shape(requested, font)
			coverage._pieces = seeded.duplicate()
			coverage._pieces[peer] = coverage._read_shaped(server, peer_line.get_rid())
			var reused: Array = coverage._shared_third_box_run(requested, font, server) if "C" in pair else coverage._shared_box_run(requested, font, server)
			if not reused.is_empty():
				var stock: Array = coverage._read_shaped(server, stock_line.get_rid())
				assert(reused.slice(1) == stock.slice(1))
				assert(Array(reused[0]).map(glyph_check) == Array(stock[0]).map(glyph_check))
			else:
				# A fallback stack with no valid square glyph is allowed to
				# keep the ordinary Label shaping path.
				var renders_box := false
				for glyph: Dictionary in coverage._pieces[peer][0].slice(2, 6):
					renders_box = renders_box or glyph.font_rid.is_valid()
				assert(not renders_box)
	coverage._pieces = seeded.duplicate()
	assert(coverage._shared_third_box_run("C □□□x", font, server).is_empty())
	assert(coverage._shared_third_box_run("C □□□■  ", font, server).is_empty())
	assert(coverage._shared_third_box_run("C □□□■", font, server).is_empty())
	coverage._pieces.clear()
	assert(coverage._shared_box_run("A □□□■  ", font, server).is_empty())
	card.queue_free()
	await process_frame
	print("GSA_OTA_SURVEY_COVERAGE_SIBLING_RUN_PASS 96")
