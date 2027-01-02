extends "res://tests/hist_01_spotter_render_smoke.gd"

func _run()->void:
	if DisplayServer.get_name()=="headless":return _fail("Native rendering required")
	if not await _enter_spotter_scout():return _fail("Scout missing")
	var scene:=current_scene;var cart:Node3D=scene.get_node("Cart")
	Engine.time_scale=10.0
	RenderingServer.render_loop_enabled=false
	await _drive(127)
	Engine.time_scale=1.0
	RenderingServer.render_loop_enabled=true
	await physics_frame
	var correction:=100.0-cart.position.x
	if absf(correction)>.2:await _drive(roundi(absf(correction)*15.0),KEY_D if correction>0 else KEY_A)
	var clear:=await _capture_at(0)
	if clear.is_empty() or clear.metadata.schema!=Sensor.STATIC_SCHEMA:return _fail("Original clear exposure missing")
	await _tap(KEY_ESCAPE);await _tap(KEY_G)
	var hazard:Node3D=scene.get_node("ScoutSpotters")
	for i in 80:
		if hazard.dog_warning_count==1:break
		await physics_frame
	if hazard.dog_warning_count!=1 or hazard.dog_contact_count!=0:return _fail("Warning absent")
	if not await _frame("alley-dog-warning"):return _fail("Warning render")
	for i in 300:
		if hazard.dog_contact_count==1:break
		await physics_frame
	if hazard.dog_contact_count!=1 or hazard.dog_stumble_s()<1:return _fail("Dog contact absent")
	if not await _frame("alley-dog-contact"):return _fail("Contact render")
	var with_dog:=await _capture_at(1)
	if with_dog.is_empty() or with_dog.metadata.schema!=Sensor.ENVIRONMENT_SCHEMA or with_dog.metadata.photo_environment.dynamic_blockers.size()!=1 or Sensor.lens_fraction(with_dog.metadata)!=0:
		return _fail("Dynamic obstacle exposure missing")
	if not await _frame("alley-dog-shutter"):return _fail("Raw capture view")
	if scene.camera_observation_at(0)!=clear or scene.camera_observation_at(1)!=with_dog:return _fail("Captured history altered")
	await _tap(KEY_ESCAPE);await _tap(KEY_U)
	var stored:=Store.load_slot(1)
	if stored.status!="verified" or stored.records!=[clear,with_dog]:return _fail("Protected receipt changed")
	print("GSA_OTA_SCOUT_ALLEY_DOG_NATIVE_PASS 1 1 2")
	quit.call_deferred()
