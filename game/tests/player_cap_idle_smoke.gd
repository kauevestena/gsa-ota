extends "res://tests/drive_loop_smoke.gd"

func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker = current_scene.get_node("Walker")
	_key(KEY_W,true)
	for i in range(180):
		await physics_frame
	_key(KEY_W,false)
	var model = walker._avatar
	var camera := root.get_camera_3d()
	var hem := 0.0
	var cap := 0.0
	var peak_visits := 0
	var was_active := false
	var standing_origin := Vector3.ZERO
	var idle_camera := Transform3D.IDENTITY
	var left_shoe := Vector3.ZERO
	var right_shoe := Vector3.ZERO
	for i in range(1050):
		await physics_frame
		if i==730:
			standing_origin=walker.global_position
			idle_camera=camera.global_transform
			left_shoe=model._ankles[0].global_position
			right_shoe=model._ankles[1].global_position
		var w: float=walker._field_weight
		var active: bool=walker._field_is_cap and w>0.001
		if active and not was_active: peak_visits+=1
		was_active=active
		cap=maxf(cap,w if active else 0.0)
		hem=maxf(hem,w if not walker._field_is_cap else 0.0)
		if active:
			var target: Vector3=model._head_pivot.to_global(Vector3(.122,.125,-.116))
			var palm: Vector3=model.wheel_palm_position(1)
			if walker.global_position.distance_to(standing_origin)>0.0003 					or not camera.global_transform.is_equal_approx(idle_camera) 					or model._ankles[0].global_position.distance_to(left_shoe)>0.001 					or model._ankles[1].global_position.distance_to(right_shoe)>0.001:
				return _fail("The idle presentation moved the player, camera or planted shoes")
			if w>0.98 and (palm.distance_to(target)>.044 or model._head_pivot.to_local(palm).x<.085):
				return _fail("The palm should reach the outside cap edge without passing through the head")
	if cap<0.95 or hem<0.95 or peak_visits!=1 or walker._field_weight!=0.0:
		return _fail("One original hem check and one separate cap adjustment must each settle")
	# Let the ordinary route re-arm the check, then interrupt the next
	# cap gesture at its peak rather than only testing the completed idle.
	_key(KEY_W,true)
	for i in range(23):
		await physics_frame
	_key(KEY_W,false)
	for i in range(875):
		await physics_frame
		if walker._field_is_cap and walker._field_weight>0.93:
			break
	if not walker._field_is_cap or walker._field_weight<0.93:
		return _fail("A new walk should re-arm the idle gesture")
	var before_move: Vector3=walker.global_position
	_key(KEY_D,true)
	for i in range(18):
		await physics_frame
	_key(KEY_D,false)
	if walker._field_weight!=0.0 or model._field_display_active or walker.global_position.x-before_move.x<0.10:
		return _fail("The arm did not release after movement interrupted the gesture")
	print("GSA_OTA_PLAYER_CAP_IDLE_PASS")
	quit()
