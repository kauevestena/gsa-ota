extends SceneTree
const TITLE := "res://Title.tscn"
const STORY := "res://campaign/story_briefing.tscn"
const FACADE := "res://campaign/hist_01_original_briefing.tscn"
const Idle = preload("res://campaign/static_reading_panel.gd")
const PAGES := [FACADE, "res://campaign/hist_04_reference_briefing.tscn",
	"res://campaign/hist_05_reference_briefing.tscn", "res://campaign/hist_06_reference_briefing.tscn",
	"res://campaign/hist_08_reference_briefing.tscn", "res://campaign/hist_10_reference_briefing.tscn",
	"res://campaign/hist_11_reference_briefing.tscn"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not _scope(): return
	print("GSA_OTA_REFERENCE_BRIEFING_IDLE_SCOPE_PASS 7")
	if "--scope-only" in OS.get_cmdline_user_args():
		quit();return
	if DisplayServer.get_name().to_lower()!="x11" or "--fixed-fps" in OS.get_cmdline_args() or OS.low_processor_usage_mode:
		_fail("Native default real-time renderer required");return
	var prior_sleep := OS.low_processor_usage_mode_sleep_usec
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	change_scene_to_file(TITLE);await scene_changed
	if not await _focus("StoryBriefing"):return
	await _tap(KEY_ENTER)
	if not await _scene(STORY):return
	var first_pixels: PackedByteArray
	var base: Array[Dictionary]=[]
	var tuned: Array[Dictionary]=[]
	for enabled in [false,true,true,false]:
		if not await _focus("FacadeDialogue"):return
		await _tap(KEY_ENTER)
		if not await _scene(FACADE):return
		var reader := current_scene
		var scope := reader.get_node("StaticReadingPanel")
		if scope._owns or OS.low_processor_usage_mode or reader._language!=0 or reader._procedure:
			_fail("Fresh scripted briefing must start unleased");return
		if enabled:scope._enable_if_available()
		await _wait_ms(350)
		if scope._owns!=enabled or OS.low_processor_usage_mode!=enabled:
			_fail("Native activation mismatch");return
		var ticks_start:=_cpu_ticks()
		var draws_start:=Engine.get_frames_drawn()
		var start:=Time.get_ticks_msec()
		await _wait_ms(1200)
		var elapsed:=Time.get_ticks_msec()-start
		var ticks:=_cpu_ticks()-ticks_start
		var draws:=Engine.get_frames_drawn()-draws_start
		if ticks_start<0 or ticks<0 or elapsed<1200:
			_fail("Timing sample missing");return
		RenderingServer.force_draw(true,0.0)
		var pixels:=root.get_texture().get_image().get_data()
		if first_pixels.is_empty():first_pixels=pixels
		elif pixels!=first_pixels:
			_fail("Static reference pixels changed");return
		print("REFERENCE_BRIEFING_IDLE_PAIR ",enabled," draws=",draws," cpu_ticks=",ticks," elapsed_ms=",elapsed)
		var result={"draws":draws,"cpu":ticks}
		if enabled:tuned.append(result)
		else:base.append(result)
		if not await _focus("Language"):return
		await _tap(KEY_ENTER)
		if reader._language!=1:
			_fail("Language input did not wake");return
		if not await _focus("Procedure"):return
		await _tap(KEY_ENTER)
		if not reader._procedure:
			_fail("Procedure input did not wake");return
		await _tap(KEY_ESCAPE)
		if not await _scene(STORY):return
		if OS.low_processor_usage_mode or OS.low_processor_usage_mode_sleep_usec!=prior_sleep:
			_fail("Reading power mode leaked across exit");return
	for i in 2:
		if base[i].draws<8 or base[i].cpu<5 or tuned[i].draws>maxf(2,base[i].draws*0.25) or tuned[i].cpu>=base[i].cpu*0.80:
			_fail("CPU/draw reduction not established in both pairs");return
	if files!=DirAccess.get_files_at("user://") or dirs!=DirAccess.get_directories_at("user://"):
		_fail("Reference reading altered saves");return
	print("GSA_OTA_REFERENCE_BRIEFING_IDLE_NATIVE_PASS 4")
	quit()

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
	if not ok:return _fail("Reference page lease ownership failed")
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
	for i in 24:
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
	printerr("Reference briefing idle: "+message)
	quit(1)
	return false
