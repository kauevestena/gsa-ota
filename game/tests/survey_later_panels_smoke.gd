extends SceneTree
## Real coverage strings from the Depot capture replay, using the shipped HUD.
const Card = preload("res://street/survey_status_card.gd")
const ROWS := [
	"A □□□□  B □□□□  C □□□□  ·  0/12 m²  ·  RMSE —  ·  0 Coords",
	"A □□□□  B □□□□  C □□■■  ·  2/12 m²  ·  RMSE —  ·  0 Coords",
	"A □□□□  B □□□■  C □□■■  ·  3/12 m²  ·  RMSE —  ·  0 Coords",
	"A □□■■  B □□■■  C □□■■  ·  6/12 m²  ·  RMSE 0.030 m  ·  0 Coords",
	"A ■■■■  B ■■■■  C ■■■■  ·  12/12 m²  ·  RMSE 0.030 m  ·  0 Coords",
	"A ■■■■  B ■■■■  C ■■■■  ·  12/12 m²  ·  RMSE 0.030 m  ·  400 Coords",
]
const VIEW := Vector2i(960, 540)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var native := DisplayServer.get_name() != "headless"
	root.size = VIEW
	TranslationServer.set_locale("en")
	var stock := Card.new()
	var trial := Card.new()
	root.add_child(stock)
	root.add_child(trial)
	stock._coverage._use_panel_fallback = false
	await process_frame
	for i in ROWS.size():
		var value: String = "Survey the three panels.\n" + ROWS[i] + "\nC  Capture    Q  QC    Enter  Deliver"
		for card in [stock, trial]:
			card.show_status(value)
		if not _expect(stock._coverage._active == trial._coverage._active and stock._coverage._measured == trial._coverage._measured
				and stock._coverage._ascent == trial._coverage._ascent and stock.size == trial.size
				and stock._coverage.accessibility_name == ROWS[i] and trial._coverage.accessibility_name == ROWS[i],
				"Changed exact glyphs, card bounds or accessibility text in row " + str(i)):
			return
		if i < 2 and not _expect(trial._coverage._panel_fonts.is_empty()
				and (trial._coverage._panel_source.is_empty() == (i == 0)),
				"Fallback inspection changed the empty or first-filled path"):
			return
		if i == 2 and not _expect(trial._coverage._panel_source.is_empty() and (not native
				or not trial._coverage._panel_fonts.is_empty()), "Later capture did not exercise the validated fallback"):
			return
		if native:
			trial.hide()
			stock.show()
			var a := await _pixels()
			stock.hide()
			trial.show()
			var b := await _pixels()
			if not _expect(not a.is_empty() and a == b, "HUD pixels changed in row " + str(i)):
				return
	trial._coverage.reset()
	if not _expect(trial._coverage._panel_source.is_empty() and trial._coverage._panel_fonts.is_empty(),
			"Room/contract reset retained a fallback"):
		return
	TranslationServer.set_locale("pt_BR")
	for i in range(3):
		trial.show_status("Practice\n" + ROWS[i] + "\nC  Capture")
	if not _expect(trial._coverage._panel_fonts.is_empty(), "Native fallback path changed outside its verified locale"):
		return
	stock.free()
	trial.free()
	await process_frame
	print("GSA_OTA_LATER_PANEL_NATIVE_PASS 6" if native else "GSA_OTA_LATER_PANEL_EXACT_PASS 6")
	quit()


func _pixels() -> PackedByteArray:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return image.get_data() if image != null and image.get_size() == VIEW else PackedByteArray()


func _expect(ok: bool, why: String) -> bool:
	if not ok:
		push_error(why)
		quit(1)
	return ok
