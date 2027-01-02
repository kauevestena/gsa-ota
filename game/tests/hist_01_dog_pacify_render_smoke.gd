extends "res://tests/hist_01_spotter_render_smoke.gd"

func _run()->void:
	if DisplayServer.get_name()=="headless":return _fail("Native render required")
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
	if clear.is_empty() or clear.metadata.schema!=Sensor.STATIC_SCHEMA:return _fail("Clear native exposure absent")
	await _tap(KEY_ESCAPE);await _tap(KEY_G)
	var hazard:Node3D=scene.get_node("ScoutSpotters")
	for i in 80:
		if hazard.dog_warning_count==1:break
		await physics_frame
	if hazard.dog_warning_count!=1 or hazard.dog_contact_count!=0:return _fail("Warning missing")
	if not await _frame("dog-pacify-warning"):return _fail("Warning render absent")
	var before_yaw:float=scene.get("_yaw_deg")
	await _tap(KEY_E)
	var d:Dictionary=hazard._dog.dogs[0]
	if d.active or d.position!=d.home or d.cooldown<34.8 or scene.get("_yaw_deg")!=before_yaw:return _fail("Pacification input or exact home")
	if not await _frame("dog-pacify-recovered"):return _fail("Recovery render absent")
	if scene.camera_observation_at(0)!=clear or hazard.dog_contact_count!=0:return _fail("Earlier raw image altered")
	await _tap(KEY_U)
	var stored:=Store.load_slot(1)
	if stored.status!="verified" or stored.records!=[clear]:return _fail("Protection altered")
	print("GSA_OTA_SCOUT_DOG_PACIFICATION_NATIVE_PASS 1 0 1")
	quit.call_deferred()
