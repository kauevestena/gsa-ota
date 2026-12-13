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
	print("GSA_OTA_SURVEY_COVERAGE_GLYPH_LAYOUT_PASS")
	print("GSA_OTA_SURVEY_STATUS_LAYOUT_PASS")
	quit()
