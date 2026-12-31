extends SceneTree
## Measure a real static commission, after the existing ordinary keyboard
## travel witness. Only travel is accelerated; all samples are real-time.
const TITLE := "res://Title.tscn"
const STORY := "res://campaign/story_briefing.tscn"
const RECON := "res://campaign/hist_01_recon.tscn"
const SAMPLE_MSEC := 1200
const Store := preload("res://campaign/hist_01_evidence_store.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name().to_lower()!="x11" or "--fixed-fps" in OS.get_cmdline_args() or OS.low_processor_usage_mode:
		_fail("Native real-time default power mode required");return
	var previous_sleep := OS.low_processor_usage_mode_sleep_usec
	change_scene_to_file(TITLE)
	await scene_changed
	for i in 3: await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _scene(STORY):return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _scene(RECON):return
	var scene := current_scene
	var cart: Node3D = scene.get_node("Cart")
	var commission: Control = scene.get_node("HUD/Commission")
	if not scene._world_idle_enabled or not scene._commission_idle_enabled or not Store.slots().is_empty():
		_fail("Native fresh commission eligibility");return
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	# Same normal-input accelerated travel as hist_01_office_approach_smoke.
	Engine.time_scale=12.0
	_key(KEY_D,true)
	for i in 285:await physics_frame
	_key(KEY_D,false)
	await physics_frame
	Engine.time_scale=1.0
	await physics_frame
	if cart.position != Vector3(232.0,0.0,0.0):
		_fail("Original office curb not reached");return
	var parked := cart.position
	var frame: PackedByteArray
	var base: Array[Dictionary]=[]
	var tuned: Array[Dictionary]=[]
	for enabled in [false,true,true,false]:
		scene._commission_idle_enabled=enabled
		await _tap(KEY_SPACE)
		if not commission.visible or not commission.get_node("Back").has_focus() or not root.disable_3d:
			_fail("Commission did not open with exclusive world suppression");return
		await _wait_ms(600)
		if OS.low_processor_usage_mode!=enabled or scene._world_idle_lease._owns!=enabled or Engine.time_scale!=1.0:
			_fail("Idle mode or real-time measure mismatch");return
		var before:=_cpu_ticks()
		var draws:=Engine.get_frames_drawn()
		var start:=Time.get_ticks_msec()
		await _wait_ms(SAMPLE_MSEC)
		var elapsed:=Time.get_ticks_msec()-start
		var ticks:=_cpu_ticks()-before
		var drawn:=Engine.get_frames_drawn()-draws
		if before<0 or ticks<0 or elapsed<SAMPLE_MSEC:
			_fail("Timing sample unavailable");return
		RenderingServer.force_draw(true,0.0)
		var pixels:=root.get_texture().get_image().get_data()
		if frame.is_empty():frame=pixels
		elif frame!=pixels:
			_fail("Commission pixels changed");return
		print("RECON_COMMISSION_IDLE_PAIR ",enabled," draws=",drawn," cpu_ticks=",ticks," elapsed_ms=",elapsed)
		var result={"draws":drawn,"cpu":ticks}
		if enabled:tuned.append(result)
		else:base.append(result)
		await _tap(KEY_C)
		if OS.low_processor_usage_mode or not commission.visible or not scene.camera_observation_at(0).is_empty():
			_fail("Commission shutter block or wake");return
		_key(KEY_A,true)
		for i in 4:await physics_frame
		_key(KEY_A,false)
		await physics_frame
		if cart.position!=parked:
			_fail("Commission allowed motion");return
		await _wait_ms(500)
		if OS.low_processor_usage_mode!=enabled:
			_fail("Commission idle did not reacquire");return
		await _tap(KEY_ENTER if enabled else KEY_ESCAPE)
		if commission.visible or root.disable_3d or OS.low_processor_usage_mode or cart.position!=parked or not Store.slots().is_empty():
			_fail("Commission close did not preserve curb and custody");return
	for i in 2:
		if base[i].draws<8 or base[i].cpu<5 or tuned[i].draws>maxf(2,base[i].draws*0.25) or tuned[i].cpu>=base[i].cpu*0.80:
			_fail("CPU/render reduction not established in both pairs");return
	await _tap(KEY_ESCAPE)
	if not await _scene(STORY):return
	if OS.low_processor_usage_mode or OS.low_processor_usage_mode_sleep_usec!=previous_sleep or files!=DirAccess.get_files_at("user://") or dirs!=DirAccess.get_directories_at("user://"):
		_fail("Commission reading changed power mode or custody on exit");return
	print("GSA_OTA_RECON_COMMISSION_IDLE_NATIVE_PASS 4")
	quit()


func _cpu_ticks() -> int:
	var file:=FileAccess.open("/proc/self/stat",FileAccess.READ)
	if file==null:return -1
	var value:=file.get_line()
	var fields:=value.substr(value.rfind(")")+2).split(" ",false)
	return int(fields[11])+int(fields[12]) if fields.size()>12 else -1


func _wait_ms(ms:int) -> void:
	var until:=Time.get_ticks_msec()+ms
	while Time.get_ticks_msec()<until: await process_frame


func _scene(path:String) -> bool:
	var until:=Time.get_ticks_msec()+3000
	while Time.get_ticks_msec()<until:
		if current_scene!=null and current_scene.scene_file_path==path:return true
		await process_frame
	_fail("Expected "+path)
	return false


func _tap(code:Key) -> void:
	_key(code,true)
	await process_frame
	_key(code,false)
	await process_frame


func _key(code:Key,down:bool) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _fail(message:String) -> void:
	printerr("Recon commission idle: "+message)
	quit(1)
