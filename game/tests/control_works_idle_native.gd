extends SceneTree
const TITLE := "res://Title.tscn"
const STORY := "res://campaign/story_briefing.tscn"
const REGIONAL := "res://campaign/regional_landmark_notes.tscn"
const CONTROL := "res://campaign/hist_01_control_lesson.tscn"
const BOARD := "res://campaign/university_offer_board.tscn"
const UNIVERSITY := "res://campaign/university_control_practice.tscn"
const SERRA := "res://campaign/hist_09_serra_practice.tscn"
const WORKS := "res://campaign/hist_10_works_practice.tscn"
const HEIGHT := "res://campaign/hist_10_works_height_practice.tscn"
const TRANSFER := "res://campaign/hist_10_works_transfer.tscn"
const Idle = preload("res://campaign/static_reading_panel.gd")
const PAGES := [CONTROL, UNIVERSITY, SERRA, WORKS, HEIGHT, TRANSFER]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not _scope(): return
	print("GSA_OTA_CONTROL_WORKS_IDLE_SCOPE_PASS 6")
	if "--scope-only" in OS.get_cmdline_user_args():
		quit();return
	if DisplayServer.get_name().to_lower()!="x11" or "--fixed-fps" in OS.get_cmdline_args() or OS.low_processor_usage_mode:
		_fail("Native default real-time renderer required");return
	var prior_sleep := OS.low_processor_usage_mode_sleep_usec
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	change_scene_to_file(TITLE);await scene_changed
	if not await _go("StoryBriefing", STORY):return
	var first_pixels: PackedByteArray
	var base: Array[Dictionary]=[]
	var tuned: Array[Dictionary]=[]
	for enabled in [false,true,true,false]:
		if not await _go("ControlLesson", CONTROL):return
		var reader := current_scene
		var scope := reader.get_node("StaticReadingPanel")
		if scope._owns or OS.low_processor_usage_mode or not reader.get_node("Center/Content/Actions/Fit").has_focus():
			_fail("Fresh scripted control lesson must start unleased");return
		if enabled:scope._enable_if_available()
		await _wait_ms(350)
		var ticks_start:=_cpu_ticks()
		var draws_start:=Engine.get_frames_drawn()
		var start:=Time.get_ticks_msec()
		await _wait_ms(1200)
		var elapsed:=Time.get_ticks_msec()-start
		var ticks:=_cpu_ticks()-ticks_start
		var draws:=Engine.get_frames_drawn()-draws_start
		if ticks_start<0 or ticks<0 or elapsed<1200 or scope._owns!=enabled or OS.low_processor_usage_mode!=enabled:
			_fail("Timing or ownership missing");return
		RenderingServer.force_draw(true,0.0)
		var pixels:=root.get_texture().get_image().get_data()
		if first_pixels.is_empty():first_pixels=pixels
		elif pixels!=first_pixels:
			_fail("Static control lesson pixels changed");return
		print("CONTROL_WORKS_IDLE_PAIR ",enabled," draws=",draws," cpu_ticks=",ticks," elapsed_ms=",elapsed)
		var timing={"draws":draws,"cpu":ticks}
		if enabled:tuned.append(timing)
		else:base.append(timing)
		await _tap(KEY_ENTER)
		if not reader.get_node("Center/Content/FitNote").text.contains("+1.00 m"):
			_fail("Fit did not wake");return
		await _tap(KEY_ENTER)
		if not reader.get_node("Center/Content/CheckNote").text.contains("-0.35 m"):
			_fail("Independent check did not wake");return
		await _tap(KEY_ESCAPE)
		if not await _scene(STORY):return
		if not _released(prior_sleep):return
	for i in 2:
		if base[i].draws<8 or base[i].cpu<5 or tuned[i].draws>maxf(2,base[i].draws*0.25) or tuned[i].cpu>=base[i].cpu*0.80:
			_fail("CPU/draw reduction not established in both pairs");return
	if not await _go("UniversityOffers", BOARD):return
	if not await _go("Practice",UNIVERSITY):return
	current_scene.get_node("StaticReadingPanel")._enable_if_available()
	for key in ["A","B","C"]:
		if not await _focus(key):return
		var button:CheckButton=root.gui_get_focus_owner()
		if not button.button_pressed:await _tap(KEY_SPACE)
	if not await _focus("Adjust"):return
	await _tap(KEY_ENTER)
	if not current_scene.get_node("Center/Content/Result").text.contains("Independent curb check"):
		_fail("University adjustment did not wake");return
	await _tap(KEY_ESCAPE)
	if not await _scene(BOARD):return
	if not _released(prior_sleep):return
	await _tap(KEY_ESCAPE)
	if not await _scene(STORY):return
	if not await _go("RegionalNotes",REGIONAL):return
	if not await _go("SerraPractice",SERRA):return
	current_scene.get_node("StaticReadingPanel")._enable_if_available()
	if not await _focus("Recheck"):return
	await _tap(KEY_ENTER)
	if not current_scene.get_node("Center/Content/Review").text.contains("Repeat check failed"):
		_fail("Serra comparison did not wake");return
	await _tap(KEY_ESCAPE)
	if not await _scene(REGIONAL):return
	if not _released(prior_sleep):return
	if not await _go("WorksPractice",WORKS):return
	current_scene.get_node("StaticReadingPanel")._enable_if_available()
	if not await _focus("Gap"):return
	await _tap(KEY_ENTER)
	if not current_scene.get_node("Center/Content/Result").text.contains("Recollect"):
		_fail("Works side check did not wake");return
	if not await _go("HeightChecks",HEIGHT):return
	if not _released(prior_sleep):return
	current_scene.get_node("StaticReadingPanel")._enable_if_available()
	if not await _focus("Missing"):return
	await _tap(KEY_ENTER)
	if not current_scene.get_node("Center/Content/Relative").text.contains("Not enough evidence"):
		_fail("Height review did not wake");return
	await _tap(KEY_ESCAPE)
	if not await _scene(WORKS):return
	if not _released(prior_sleep):return
	if not await _go("FieldPad",TRANSFER):return
	current_scene.get_node("StaticReadingPanel")._enable_if_available()
	if not await _focus("Moved"):return
	await _tap(KEY_ENTER)
	if not current_scene.get_node("Center/Content/Result").text.contains("interrupted"):
		_fail("Transfer example did not wake");return
	await _tap(KEY_ESCAPE)
	if not await _scene(WORKS):return
	await _tap(KEY_ESCAPE)
	if not await _scene(REGIONAL):return
	if not _released(prior_sleep):return
	if files!=DirAccess.get_files_at("user://") or dirs!=DirAccess.get_directories_at("user://"):
		_fail("Practice altered saves");return
	print("GSA_OTA_CONTROL_WORKS_IDLE_NATIVE_PASS 4")
	quit()

func _released(prior_sleep:int)->bool:
	if OS.low_processor_usage_mode or OS.low_processor_usage_mode_sleep_usec!=prior_sleep:
		return _fail("Reading power mode leaked")
	return true

func _go(button:String,path:String)->bool:
	if not await _focus(button):return false
	await _tap(KEY_ENTER)
	return await _scene(path)

func _scope() -> bool:
	var prior_mode:=OS.low_processor_usage_mode
	var prior_sleep:=OS.low_processor_usage_mode_sleep_usec
	var ok:=true
	for path: String in PAGES:
		OS.low_processor_usage_mode=false
		OS.low_processor_usage_mode_sleep_usec=8147
		var panel: Node=(load(path) as PackedScene).instantiate()
		root.add_child(panel)
		var scope:=panel.get_node("StaticReadingPanel")
		ok=ok and scope.get_script()==Idle and not scope._owns and not OS.low_processor_usage_mode
		scope._enable_if_available()
		scope._enable_if_available()
		ok=ok and scope._owns and OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec==2000
		panel.free()
		ok=ok and not OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec==8147
		OS.low_processor_usage_mode=true
		panel=(load(path) as PackedScene).instantiate()
		root.add_child(panel)
		scope=panel.get_node("StaticReadingPanel")
		scope._enable_if_available()
		ok=ok and not scope._owns and OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec==8147
		panel.free()
		ok=ok and OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec==8147
	OS.low_processor_usage_mode=prior_mode
	OS.low_processor_usage_mode_sleep_usec=prior_sleep
	if not ok:return _fail("Control/works practice lease ownership failed")
	return true

func _cpu_ticks() -> int:
	var file:=FileAccess.open("/proc/self/stat",FileAccess.READ)
	if file==null:return -1
	var value:=file.get_line()
	var fields:=value.substr(value.rfind(")")+2).split(" ",false)
	return int(fields[11])+int(fields[12]) if fields.size()>12 else -1

func _wait_ms(ms:int) -> void:
	var until:=Time.get_ticks_msec()+ms
	while Time.get_ticks_msec()<until:await process_frame

func _focus(target:String) -> bool:
	for i in 32:
		var owner:=root.gui_get_focus_owner()
		if owner!=null and String(owner.name)==target:return true
		await _tap(KEY_TAB)
	return _fail("Missing focus: "+target)

func _scene(path:String) -> bool:
	var until:=Time.get_ticks_msec()+3000
	while Time.get_ticks_msec()<until:
		if current_scene!=null and current_scene.scene_file_path==path:
			await process_frame
			return true
		await process_frame
	return _fail("Missing scene: "+path)

func _tap(key:Key) -> void:
	for pressed in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=key
		event.physical_keycode=key
		event.pressed=pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
	await process_frame

func _fail(message:String) -> bool:
	printerr("Control/works practice idle: "+message)
	quit(1)
	return false
