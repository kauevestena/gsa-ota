extends "res://tests/hist_01_photo_support_smoke.gd"

func _run()->void:
	if change_scene_to_file(TITLE)!=OK or not await _wait_for(TITLE):return _fail("Title missing")
	for i in 3:await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):return _fail("Briefing missing")
	await _tap(KEY_TAB);await _tap(KEY_ENTER)
	if not await _wait_for(RECON):return _fail("Scout missing")
	var scene:=current_scene
	if scene.has_node("ScoutSpotters"):return _fail("Default changed")
	await _drive(60,KEY_S);await _drive(810,KEY_D)
	var cart:Node3D=scene.get_node("Cart")
	if cart.position.x<65 or cart.position.x>73 or absf(cart.position.z-4)>.5:return _fail("Pigeon approach wrong "+str(cart.position))
	await _tap(KEY_J)
	var hazard:Node3D=scene.get_node("ScoutSpotters")
	var flock:=hazard.get_node("PigeonFlock") as Node3D
	if hazard.enabled or hazard.mud_enabled or hazard.dog_enabled or not flock.visible or flock.get_child_count()!=14:return _fail("Pigeon-only mode")
	for i in 85:await physics_frame
	if hazard.pigeon_count!=0:return _fail("Early pigeon contact")
	for i in 20:await physics_frame
	if hazard.pigeon_count!=1 or not is_equal_approx(hazard.obstruction,.16):return _fail("First pigeon contact")
	for i in 1490:await physics_frame
	if hazard.pigeon_count!=1:return _fail("Cooldown too short")
	for i in 130:await physics_frame
	if hazard.pigeon_count!=2 or not is_equal_approx(hazard.obstruction,.32):return _fail("Second pigeon contact")
	await _tap(KEY_J)
	if flock.visible or not is_equal_approx(hazard.obstruction,.32):return _fail("Stop rewrote lens")
	_key(KEY_L,true)
	for i in 190:await physics_frame
	_key(KEY_L,false)
	if hazard.cleaned_count!=1 or not is_zero_approx(hazard.obstruction):return _fail("Pigeon cleaning")
	print("GSA_OTA_SCOUT_PIGEON_KEYBOARD_PASS 14 2 1")
	quit.call_deferred()
