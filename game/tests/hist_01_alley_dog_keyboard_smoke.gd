extends "res://tests/hist_01_spotter_keyboard_smoke.gd"

func _enter_dog()->bool:
	if not await _enter_spotter_scout():return false
	var cart:Node3D=current_scene.get_node("Cart")
	Engine.time_scale=10.0
	RenderingServer.render_loop_enabled=false
	await _drive(121)
	Engine.time_scale=1.0
	RenderingServer.render_loop_enabled=true
	await physics_frame
	var correction:=96.0-cart.position.x
	if absf(correction)>.25:await _drive(roundi(absf(correction)*15.0),KEY_D if correction>0 else KEY_A)
	return absf(cart.position.x-96.0)<.8

func _run()->void:
	if not await _enter_dog():return _fail("Original Commerce dog route missing")
	var scene:=current_scene;var cart:Node3D=scene.get_node("Cart")
	if scene.has_node("ScoutSpotters"):return _fail("Default changed")
	await _tap(KEY_G)
	var hazard:Node3D=scene.get_node("ScoutSpotters")
	if not hazard.dog_enabled or hazard.enabled or hazard.mud_enabled or not hazard.get_node("CommerceAlleyDog").visible:
		return _fail("G did not open standalone alley-dog encounter")
	for i in 215:
		if hazard.dog_contact_count>0:break
		await physics_frame
	if hazard.dog_contact_count!=1 or hazard.dog_warning_count!=1 or hazard.dog_stumble_s()<1.1:
		return _fail("Dog source warning/contact missing "+str([hazard.dog_contact_count,hazard.dog_warning_count,hazard._dog.dogs[0]]))
	var previous:=cart.position
	await _drive(30)
	var slowed:=cart.position.x-previous.x
	if slowed<.25 or slowed>.80:return _fail("Actual stumble speed not limited "+str(slowed))
	for i in 90:await physics_frame
	var after:=cart.position
	await _drive(30)
	var fast:=cart.position.x-after.x
	if fast<1.8 or fast>2.2:return _fail("Ordinary handcart speed did not recover "+str(fast))
	await _tap(KEY_G)
	if hazard.dog_enabled or hazard.get_node("CommerceAlleyDog").visible or hazard.dog_contact_count!=1:
		return _fail("Dog opt-out or per-activation contact wrong")
	print("GSA_OTA_SCOUT_ALLEY_DOG_KEYBOARD_PASS ",hazard.dog_warning_count," ",hazard.dog_contact_count," ",snappedf(slowed,.1)," ",snappedf(fast,.1))
	quit.call_deferred()
