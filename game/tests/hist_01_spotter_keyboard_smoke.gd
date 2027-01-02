extends "res://tests/hist_01_photo_support_smoke.gd"


func _enter_spotter_scout() -> bool:
	if change_scene_to_file(TITLE)!=OK or not await _wait_for(TITLE):
		return false
	for i in 3:
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		return false
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	return await _wait_for(RECON)


func _travel_to_frontage_five() -> bool:
	var cart: Node3D = current_scene.get_node("Cart")
	Engine.time_scale=10.0
	RenderingServer.render_loop_enabled=false
	await _drive(67)
	Engine.time_scale=1.0
	RenderingServer.render_loop_enabled=true
	await physics_frame
	var correction:=60.0-cart.position.x
	if absf(correction)>0.3:
		await _drive(roundi(absf(correction)*15.0),KEY_D if correction>0.0 else KEY_A)
	return absf(cart.position.x-60.0)<1.1


func _await_warning(hazard: Node3D) -> bool:
	for i in 80:
		if hazard.warning_count==1:
			return hazard.flyer_count==0 and is_zero_approx(hazard.obstruction)
		await physics_frame
	return false


func _await_flyer(hazard: Node3D) -> bool:
	for i in 230:
		if hazard.flyer_count==1:
			return is_equal_approx(hazard.obstruction,.35)
		await physics_frame
	return false


func _clean_interruption(hazard: Node3D) -> bool:
	_key(KEY_L,true)
	for i in 90:
		await physics_frame
	if hazard.cleaning_s < 1.2 or hazard.obstruction<.34:
		_key(KEY_L,false)
		return false
	# Actual cart movement must reset the stopped timer.
	_key(KEY_D,true)
	for i in 8:
		await physics_frame
	_key(KEY_D,false)
	if hazard.cleaning_s > 0.08 or hazard.obstruction<.34:
		_key(KEY_L,false)
		return false
	_key(KEY_L,false)
	await _drive(8,KEY_A)
	await physics_frame
	return is_zero_approx(hazard.cleaning_s) and is_equal_approx(hazard.obstruction,.35)


func _clean_full(hazard: Node3D) -> bool:
	_key(KEY_L,true)
	for i in 150:
		await physics_frame
	if hazard.obstruction<.34 or hazard.cleaning_s<2.4:
		_key(KEY_L,false)
		return false
	for i in 40:
		await physics_frame
		if is_zero_approx(hazard.obstruction):
			break
	_key(KEY_L,false)
	await physics_frame
	return is_zero_approx(hazard.obstruction) and hazard.cleaned_count==1


func _run() -> void:
	if not await _enter_spotter_scout() or not await _travel_to_frontage_five():
		return _fail("No ordinary Scout route")
	var scene:=current_scene
	if scene.has_node("ScoutSpotters"):
		return _fail("Default Scout unexpectedly enabled a hazard")
	await _tap(KEY_H)
	var hazard: Node3D = scene.get_node_or_null("ScoutSpotters")
	if hazard==null or not hazard.enabled or hazard.get_child_count()!=2:
		return _fail("Keyboard H did not enable two spotters")
	var west: Node3D=hazard.get_node("spotter_commerce_west")
	var mid: Node3D=hazard.get_node("spotter_commerce_mid")
	if not west.position.is_equal_approx(Vector3(58,0,-2.6)) or not mid.position.is_equal_approx(Vector3(152,0,-2.6)):
		return _fail("Spotter source positions changed")
	if not await _await_warning(hazard) or not await _await_flyer(hazard):
		return _fail("Physical warning/flyer did not occur")
	await _tap(KEY_H)
	if hazard.enabled or hazard.visible or not is_equal_approx(hazard.obstruction,.35):
		return _fail("Pausing incorrectly cleaned lens")
	var cart:Node3D=scene.get_node("Cart")
	var pose:=cart.position
	if not await _clean_interruption(hazard) or not await _clean_full(hazard):
		return _fail("Stopped cleaning threshold wrong")
	if cart.position!=pose:
		return _fail("Keyboard movement interruption did not return to matched pose "+str([pose,cart.position]))
	print("GSA_OTA_SCOUT_SPOTTER_KEYBOARD_PASS 2 1 1 1")
	quit()
