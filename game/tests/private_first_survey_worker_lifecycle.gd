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
		print("GSA_OTA_PRIVATE_LOW_CPU_FONT_GUARD_PASS")
		quit()
		return
	hud.prepare_coverage_font()
	hud.prepare_coverage_font()
	var started := Time.get_ticks_usec()
	hud.show_status(INITIAL)
	print("GSA_OTA_PRIVATE_IMMEDIATE_SHAPE_US ", Time.get_ticks_usec()-started)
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
	print("GSA_OTA_PRIVATE_FONT_LIFECYCLE_PASS")
	quit()

func _fail(s: String) -> void:
	push_error(s)
	quit(1)
