extends SceneTree

const Card = preload("res://street/survey_status_card.gd")
const EMPTY := "A □□□□  B □□□□  C □□□□  ·  0/12 m²  ·  RMSE —  ·  0 Coords"
const FIRST := "A □□□□  B □□□□  C □□■■  ·  2/12 m²  ·  RMSE —  ·  0 Coords"
const SECOND := "A □□□□  B □□□■  C □□■■  ·  3/12 m²  ·  RMSE —  ·  0 Coords"
const FINAL := "A ■■■■  B ■■■■  C ■■■■  ·  12/12 m²  ·  RMSE 0.030 m  ·  0 Coords"
const VIEW := Vector2i(960, 540)
var _render := "--render" in OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if _render and DisplayServer.get_name() == "headless":
		return _fail("The HUD pixel comparison requires a renderer")
	root.size = VIEW
	TranslationServer.set_locale("en")
	var hud := Card.new()
	root.add_child(hud)
	var source := hud._lines[1]
	var coverage := hud._coverage
	var font := source.get_theme_font("font")
	var server := TextServerManager.get_primary_interface()
	_status(hud, EMPTY)
	if not coverage._reuse_observed_filled_boxes("B □□□■  ", font, server).is_empty():
		return _fail("A fresh HUD used an unobserved glyph")
	_status(hud, FIRST)
	var eligible := not coverage._reuse_observed_filled_boxes("B □□□■  ", font, server).is_empty()
	var expected_pieces: Array[String] = ["A □□□■  ", "B □□□■  ", "C □□□■", "A ■■■■  ", "B ■■■■  ", "C ■■■■"]
	for part: String in expected_pieces:
		var got: Array = coverage._reuse_observed_filled_boxes(part, font, server)
		var shaped: TextLine = coverage._shape(part, font)
		var expected: Array = coverage._read_shaped(server, shaped.get_rid())
		if (eligible and got != expected) or (not eligible and not got.is_empty()):
			return _fail("Reused glyph, face, spacing or line metrics differ from TextServer: " + part)
	for part: String in ["C ■□□■", "C □□■■", "B ■□□□  "]:
		if not coverage._reuse_observed_filled_boxes(part, font, server).is_empty():
			return _fail("Unexpected box pattern used the narrow glyph composition")
	if _render:
		if not eligible:
			return _fail("Native comparison needs the verified fallback font pairing")
		if not await _pixels_match(hud, SECOND, [1], server, font):
			return _fail("Second capture HUD differs from the independently shaped pixels")
		if not await _pixels_match(hud, FINAL, [0, 1, 2], server, font):
			return _fail("Final capture HUD differs from the independently shaped pixels")
		print("GSA_OTA_SURVEY_DONOR_NATIVE_PASS 2")
	if eligible:
		var donor_glyph: Dictionary = coverage._pieces["C □□■■"][0][4]
		var old: RID = donor_glyph.font_rid
		donor_glyph.font_rid = RID()
		var accepted := not coverage._reuse_observed_filled_boxes("B □□□■  ", font, server).is_empty()
		donor_glyph.font_rid = old
		if accepted:
			return _fail("A retired font face remained eligible")
		font.emit_changed()
		if not coverage._reuse_observed_filled_boxes("B □□□■  ", font, server).is_empty():
			return _fail("A changed font left the previous donor eligible")
	TranslationServer.set_locale("pt_BR")
	coverage.reset()
	_status(hud, EMPTY)
	_status(hud, FIRST)
	if not coverage._reuse_observed_filled_boxes("B □□□■  ", font, server).is_empty():
		return _fail("A different locale bypassed normal shaping")
	TranslationServer.set_locale("en")
	var custom_font := FontVariation.new()
	custom_font.base_font = font
	source.add_theme_font_override("font", custom_font)
	if coverage.set_row(EMPTY, source) != Vector2.ZERO:
		return _fail("A customized theme font lost the original label")
	source.remove_theme_font_override("font")
	source.add_theme_constant_override("outline_size", 2)
	if coverage.set_row(EMPTY, source) != Vector2.ZERO:
		return _fail("An outlined label lost the original shaping path")
	source.remove_theme_constant_override("outline_size")
	hud.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_status(hud, EMPTY)
	if hud._fallback == null or not hud._fallback.visible or coverage.visible:
		return _fail("RTL lost the unsplit label")
	hud.queue_free()
	await process_frame
	print("GSA_OTA_SURVEY_DONOR_GLYPHS_PASS " + ("reused" if eligible else "fallback"))
	quit()


func _status(hud: Card, row: String) -> void:
	hud.show_status("Capture from distinct viewpoints.\n%s\nA survey status note.\nC  Capture    Q  QC    Enter  Deliver" % row)


func _pixels_match(hud: Card, row: String, target_parts: Array[int], server: TextServer, font: Font) -> bool:
	_status(hud, row)
	var coverage := hud._coverage
	var measured: Array[Array] = coverage._active.duplicate()
	var normal: Array[Array] = measured.duplicate()
	var parts := [row.substr(0, 8), row.substr(8, 8), row.substr(16, 6)]
	for i in target_parts:
		if coverage._reuse_observed_filled_boxes(parts[i], font, server).is_empty():
			return false
		var uncomposed: TextLine = coverage._shape(parts[i], font)
		normal[i] = coverage._read_shaped(server, uncomposed.get_rid())[0]
	var stock := await _draw(coverage, normal)
	var candidate := await _draw(coverage, measured)
	var again := await _draw(coverage, normal)
	coverage._active = measured
	coverage.queue_redraw()
	return not stock.is_empty() and stock == again and candidate == stock


func _draw(coverage: Card.CoverageLine, runs: Array[Array]) -> PackedByteArray:
	coverage._active = runs
	coverage.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var rendered := root.get_texture().get_image()
	return rendered.get_data() if rendered != null and rendered.get_size() == VIEW else PackedByteArray()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
