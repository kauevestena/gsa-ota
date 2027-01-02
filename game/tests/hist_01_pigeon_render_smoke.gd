extends "res://tests/hist_01_spotter_render_smoke.gd"

func _run()->void:
	if DisplayServer.get_name()=="headless":return _fail("Native rendering required")
	if not await _enter_spotter_scout():return _fail("Scout missing")
	var scene:=current_scene
	RenderingServer.render_loop_enabled=false
	await _drive(60,KEY_S);await _drive(810,KEY_D)
	RenderingServer.render_loop_enabled=true
	await physics_frame
	var cart:=scene.get_node("Cart") as Node3D
	if cart.position.x<65 or cart.position.x>73:return _fail("Pigeon approach")
	var prior:=await _capture_at(0)
	if prior.is_empty() or Sensor.lens_fraction(prior.metadata)!=0:return _fail("Prior clear photo missing")
	await _tap(KEY_ESCAPE);await _tap(KEY_J)
	var hazard:=scene.get_node("ScoutSpotters") as Node3D
	if not await _frame("pigeon-flock-overhead"):return _fail("Flock view")
	for i in 110:await physics_frame
	if hazard.pigeon_count!=1 or not is_equal_approx(hazard.obstruction,.16):return _fail("Pigeon contact")
	if not await _frame("pigeon-splash-warning"):return _fail("Splash feedback")
	await _tap(KEY_J)
	var dirty:=await _capture_at(1)
	if dirty.is_empty() or not is_equal_approx(Sensor.lens_fraction(dirty.metadata),.16):return _fail("Dirty metadata")
	if not await _frame("pigeon-dirty-shutter"):return _fail("Dirty photo")
	await _tap(KEY_ESCAPE)
	_key(KEY_L,true)
	for i in 190:await physics_frame
	_key(KEY_L,false);await physics_frame
	if hazard.cleaned_count!=1 or not is_zero_approx(hazard.obstruction):return _fail("Clean condition")
	var clean:=await _capture_at(2)
	if clean.is_empty() or Sensor.lens_fraction(clean.metadata)!=0 or clean.metadata.pose!=dirty.metadata.pose:return _fail("Matched clean")
	if not await _frame("pigeon-clean-shutter"):return _fail("Clean photo")
	var a:=_decode(dirty);var b:=_decode(clean)
	if a==null or b==null:return _fail("Raw images missing")
	var affected:=0;var outside:=0
	for y in Sensor.IMAGE_SIZE.y:
		for x in Sensor.IMAGE_SIZE.x:
			if a.get_pixel(x,y)==b.get_pixel(x,y):continue
			var row:=y%180;var phase:=row%90
			var shift:=(phase-22 if phase<45 else 67-phase)+(row*13)%17-8
			if y>=180:shift=-shift
			if x<102+shift:affected+=1
			else:outside+=1
	if affected!=36720 or outside!=0:return _fail("Unexpected raw pigeon mask "+str([affected,outside]))
	var dir:=OS.get_environment("GSA_OTA_SPOTTER_EVIDENCE")
	if not dir.is_empty():
		for row in [[dirty,"pigeon-dirty-raw.png"],[clean,"pigeon-clear-raw.png"]]:
			var out:=FileAccess.open(dir.path_join(row[1]),FileAccess.WRITE)
			if out==null:return _fail("Raw evidence")
			out.store_buffer(row[0].png);out.close()
	for i in 3:
		if scene.camera_observation_at(i)!=[prior,dirty,clean][i]:return _fail("Raw history altered")
	await _tap(KEY_ESCAPE);await _tap(KEY_U)
	var stored:=Store.load_slot(1)
	if stored.status!="verified" or stored.records!=[prior,dirty,clean]:return _fail("Protected history differs")
	print("GSA_OTA_SCOUT_PIGEON_NATIVE_PIXELS_PASS ",affected," ",outside)
	print("GSA_OTA_SCOUT_PIGEON_CUSTODY_PASS 3")
	quit.call_deferred()
