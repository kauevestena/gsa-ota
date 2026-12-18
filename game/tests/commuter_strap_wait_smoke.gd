extends SceneTree
## Give a live commuter room after an ordinary yield. Only the entry
## stance is staged; both actors, their support and the camera run normally.
const Human = preload("res://street/street_human.gd")
const Resident = preload("res://street/pedestrian.gd")
const Walker = preload("res://street/walker.gd")


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key, down: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.pressed = down
	Input.parse_input_event(key)


func _fail(reason: String) -> void:
	_key(KEY_A, false)
	push_error(reason)
	quit(1)


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker := current_scene.get_node("Walker") as Walker
	var commuter := current_scene.get_node("Pedestrians").get_child(1) as Resident
	var model: Human = commuter._avatar
	var camera := root.get_camera_3d()
	if model.outfit_id != "crossbody commuter" or -commuter.global_basis.z.z < 0.8:
		_fail("The ordinary returning commuter no longer uses the authored strap.")
		return
	walker.global_position = Vector3(commuter.start.x - 0.19, 0.94, commuter.global_position.z + 4.0)
	for tick in 12:
		await physics_frame
	var held := 0
	var resume := 0
	var first_soles: Array[Transform3D] = []
	var gap := INF
	var held_reach := 0.0
	var last_reach := -1.0
	var greatest_step := 0.0
	for _tick in 445:
		await physics_frame
		if root.get_camera_3d() != camera or not walker.is_on_floor():
			_fail("The test left the ordinary walking camera or pavement.")
			return
		var offset := walker.global_position - commuter.global_position
		if held < 54:
			gap = minf(gap, Vector2(offset.x, offset.z).length())
		var reach := model._body.to_local(model.wheel_palm_position(0)).distance_to(Human.COMMUTER_STRAP_REACH)
		if last_reach >= 0.0:
			greatest_step = maxf(greatest_step, absf(reach - last_reach))
		if commuter._yield_rate < 0.94 or resume > 0:
			last_reach = reach
		if held < 54 and commuter._yield_rate < 0.005 and commuter._yield_mark >= 0.0:
			var soles: Array[Transform3D] = [model._ankles[0].global_transform, model._ankles[1].global_transform]
			if first_soles.is_empty():
				first_soles = soles
			elif not soles[0].is_equal_approx(first_soles[0]) or not soles[1].is_equal_approx(first_soles[1]):
				_fail("The strap gesture disturbed a planted shoe.")
				return
			held += 1
			held_reach = maxf(held_reach, reach)
			if held == 54:
				_key(KEY_A, true)
		elif held == 54:
			resume += 1
			if resume == 23:
				_key(KEY_A, false)
			if resume == 75:
				break
	if held != 54 or resume != 75 or gap < 0.70 or gap > 1.22 or commuter._yield_rate < 0.98:
		_fail("The ordinary commuter did not yield and resume on the same sidewalk.")
		return
	if held_reach > 0.06 or greatest_step > 0.065:
		_fail("The strap hand dropped or jumped through the yield: %.1f mm hold, %.1f mm peak radial step." %
			[held_reach * 1000.0, greatest_step * 1000.0])
		return
	var before := model.find_child("StreetSatchel", true, false) as MeshInstance3D
	if before == null:
		_fail("The ordinary commuter has no satchel surface.")
		return
	var expected := var_to_bytes(before.mesh.surface_get_arrays(0))
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var fresh := (current_scene.get_node("Pedestrians").get_child(1) as Resident)._avatar
	var bag := fresh.find_child("StreetSatchel", true, false) as MeshInstance3D
	if bag == null or var_to_bytes(bag.mesh.surface_get_arrays(0)) != expected or bag.skin == null \
			or bag.get_node_or_null(bag.skeleton) != fresh._waist_rig:
		_fail("Satchel reuse changed its mesh or fresh skin binding.")
		return
	print("GSA_OTA_COMMUTER_SATCHEL_REENTRY_PASS")
	print("GSA_OTA_COMMUTER_STRAP_WAIT_PASS %.1f mm hold, %.1f mm peak radial step." %
		[held_reach * 1000.0, greatest_step * 1000.0])
	quit()
