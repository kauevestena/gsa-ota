extends "res://tests/hist_01_spotter_render_smoke.gd"

func _run()->void:
	if DisplayServer.get_name()=="headless":return _fail("Native rendering required")
	if not await _enter_spotter_scout():return _fail("Scout missing")
	var scene:=current_scene
	await _tap(KEY_N)
	var hazard:Node3D=scene.get_node("ScoutSpotters")
	if hazard.enabled or not hazard.mud_enabled:return _fail("Mud-only mode")
	RenderingServer.render_loop_enabled=false
	await _drive(60,KEY_S);await _drive(420,KEY_D)
	_key(KEY_SHIFT,true);await _drive(420,KEY_D);_key(KEY_SHIFT,false)
	RenderingServer.render_loop_enabled=true
	await physics_frame
	if hazard.mud_count!=0:return _fail("Slow approach splashed")
	if not await _frame("mud-puddle-before"):return _fail("Puddle view")
	var clear_before:=await _capture_at(0)
	if clear_before.is_empty() or Sensor.lens_fraction(clear_before.metadata)!=0:return _fail("Clear slow shutter missing")
	await _tap(KEY_ESCAPE)
	await _drive(30,KEY_A);await _drive(30,KEY_D)
	if hazard.mud_count!=1 or not is_equal_approx(hazard.obstruction,.28):return _fail("Physical mud splash missing")
	if not await _frame("mud-splash-warning"):return _fail("Mud splash feedback")
	await _tap(KEY_N)
	var dirty:=await _capture_at(1)
	if dirty.is_empty() or not is_equal_approx(Sensor.lens_fraction(dirty.metadata),.28):return _fail("Dirty metadata missing")
	if not await _frame("mud-dirty-shutter"):return _fail("Dirty shutter image")
	await _tap(KEY_ESCAPE)
	_key(KEY_L,true)
	for i in 190:await physics_frame
	_key(KEY_L,false);await physics_frame
	if hazard.cleaned_count!=1 or not is_zero_approx(hazard.obstruction):return _fail("Cleaning")
	var clean:=await _capture_at(2)
	if clean.is_empty() or Sensor.lens_fraction(clean.metadata)!=0 or clean.metadata.pose!=dirty.metadata.pose:
		return _fail("Matched clean shot missing")
	if not await _frame("mud-clean-shutter"):return _fail("Clean shutter image")
	var a:=_decode(dirty);var b:=_decode(clean)
	if a==null or b==null:return _fail("Raw images missing")
	var affected:=0;var outside:=0
	for y in Sensor.IMAGE_SIZE.y:
		for x in Sensor.IMAGE_SIZE.x:
			if a.get_pixel(x,y)!=b.get_pixel(x,y):
				var row:=y%180
				var phase:=row%90
				var shift:=(phase-22 if phase<45 else 67-phase)+(row*13)%17-8
				if y>=180:shift=-shift
				if x<179+shift:affected+=1
				else:outside+=1
	if affected!=64440 or outside!=0:return _fail("Raw mud pixels differ "+str([affected,outside]))
	var dir:=OS.get_environment("GSA_OTA_SPOTTER_EVIDENCE")
	if not dir.is_empty():
		for row in [[dirty,"mud-dirty-raw.png"],[clean,"mud-clear-raw.png"]]:
			var out:=FileAccess.open(dir.path_join(row[1]),FileAccess.WRITE)
			if out==null:return _fail("Raw evidence output")
			out.store_buffer(row[0].png);out.close()
	for i in 3:
		if scene.camera_observation_at(i)!=[clear_before,dirty,clean][i]:return _fail("Raw history altered")
	await _tap(KEY_ESCAPE);await _tap(KEY_U)
	var stored:=Store.load_slot(1)
	if stored.status!="verified" or stored.records!=[clear_before,dirty,clean]:
		return _fail("Protected custody differs")
	print("GSA_OTA_SCOUT_MUD_NATIVE_PIXELS_PASS ",affected," ",outside)
	print("GSA_OTA_SCOUT_MUD_CUSTODY_PASS 3")
	quit.call_deferred()
