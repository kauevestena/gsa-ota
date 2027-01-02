extends "res://tests/hist_01_alley_dog_keyboard_smoke.gd"

func _run()->void:
	if not await _enter_dog():return _fail("Original Commerce dog route missing")
	var scene:=current_scene
	var original_yaw:float=scene.get("_yaw_deg")
	await _tap(KEY_E)
	if scene.get("_yaw_deg")==original_yaw:return _fail("Inactive E no longer changes camera yaw")
	await _tap(KEY_Q)
	if scene.get("_yaw_deg")!=original_yaw:return _fail("Yaw did not return")
	await _tap(KEY_G)
	var hazard:Node3D=scene.get_node("ScoutSpotters")
	for i in 80:
		if hazard.dog_warning_count==1:break
		await physics_frame
	if hazard.dog_warning_count!=1 or hazard.dog_contact_count!=0:return _fail("Original warning missing")
	await _tap(KEY_E)
	var d:Dictionary=hazard._dog.dogs[0]
	if d.active or d.position!=d.home or d.cooldown<34.8 or d.cooldown>35 or scene.get("_yaw_deg")!=original_yaw:
		return _fail("Original E pacification failed "+str(d))
	await _tap(KEY_E)
	if scene.get("_yaw_deg")==original_yaw:return _fail("Inactive dog swallowed ordinary E")
	await _tap(KEY_Q)
	Engine.time_scale=10.0
	RenderingServer.render_loop_enabled=false
	for i in 260:
		if hazard.dog_warning_count==2:break
		await physics_frame
	Engine.time_scale=1.0
	RenderingServer.render_loop_enabled=true
	if hazard.dog_warning_count!=2:return _fail("Cooldown did not expire")
	for i in 220:
		if hazard.dog_contact_count==1:break
		await physics_frame
	if hazard.dog_contact_count!=1 or hazard.dog_stumble_s()<1.1:return _fail("Second encounter contact missing")
	var before:float=hazard.dog_stumble_s()
	await _tap(KEY_E)
	d=hazard._dog.dogs[0]
	if d.active or d.position!=d.home or not d.contact or d.cooldown<34.8 or hazard.dog_stumble_s()<before-.12 or hazard.dog_stumble_s()>before or scene.get("_yaw_deg")!=original_yaw:
		return _fail("Pacification erased previously applied stumble or changed camera")
	print("GSA_OTA_SCOUT_DOG_PACIFICATION_KEYBOARD_PASS 2 1 2")
	quit.call_deferred()
