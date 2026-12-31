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
	var peak_free_hand := 0.0
	var max_free_step := 0.0
	var last_free := Vector3.INF
	var relaxed := false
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
			var free := model.to_local(model.wheel_palm_position(1))
			if last_free.is_finite():
				max_free_step = maxf(max_free_step, last_free.distance_to(free))
			last_free = free
			peak_free_hand = maxf(peak_free_hand, free.y)
			if free.y > 1.13 and (free.x < 0.19 or free.x > 0.38):
				_fail("The raised hand crossed the jacket or extended outside its normal reach.")
				return
			if held > 46 and free.y < 1.03:
				relaxed = true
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
	if peak_free_hand < 1.22 or peak_free_hand > 1.31 or max_free_step > 0.072 or not relaxed:
		_fail("The commuter did not lift and relax the free hand smoothly: %.1f mm peak, %.1f mm/tick." % [
			peak_free_hand * 1000.0, max_free_step * 1000.0])
		return
	print("GSA_OTA_COMMUTER_FREE_HAND_ACK_PASS")
	var before := model.find_child("StreetSatchel", true, false) as MeshInstance3D
	if before == null:
		_fail("The ordinary commuter has no satchel surface.")
		return
	var expected := var_to_bytes(before.mesh.surface_get_arrays(0))
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var next_commuter := current_scene.get_node("Pedestrians").get_child(1) as Resident
	var fresh := next_commuter._avatar
	var bag := fresh.find_child("StreetSatchel", true, false) as MeshInstance3D
	if bag == null or var_to_bytes(bag.mesh.surface_get_arrays(0)) != expected or bag.skin == null \
			or bag.get_node_or_null(bag.skeleton) != fresh._waist_rig:
		_fail("Satchel reuse changed its mesh or fresh skin binding.")
		return
	var shape := bag.mesh.surface_get_arrays(0)
	var corners: PackedInt32Array = shape[Mesh.ARRAY_INDEX]
	var points: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var box := bag.mesh.get_aabb()
	if corners.size() != 420 or box.size.x < 0.166 \
			or not is_equal_approx(box.position.y, 0.914) or not is_equal_approx(box.end.y, 1.088):
		_fail("The commuter satchel lost its packed side or moved the original hem.")
		return
	for point in points:
		if not bag.custom_aabb.has_point(point):
			_fail("The satchel left its clothing culling bounds.")
			return
	print("GSA_OTA_COMMUTER_PACKED_SATCHEL_PASS 140")
	print("GSA_OTA_COMMUTER_SATCHEL_REENTRY_PASS")
	print("GSA_OTA_COMMUTER_STRAP_WAIT_PASS %.1f mm hold, %.1f mm peak radial step." %
		[held_reach * 1000.0, greatest_step * 1000.0])
	var eyes_first := false
	var peak_yaw := 0.0
	var settled := false
	for tick in 1250:
		await physics_frame
		var leg = next_commuter._legs[next_commuter._active_leg(next_commuter._elapsed)]
		var until: float = leg.starts_at + leg.travel_time - next_commuter._elapsed
		var yaw := absf(next_commuter._glance_yaw)
		var eyes := absf(next_commuter._eye_yaw)
		if next_commuter._yield_mark >= 0.0 or next_commuter._glance_time > 0.0:
			_fail("A passerby replaced the ordinary return glance.")
			return
		if until > 0.14 and until < 0.28 and eyes > deg_to_rad(3.0) and yaw < deg_to_rad(2.0):
			eyes_first = true
		if until <= 0.04 and until >= -0.30 * leg.turn_time:
			peak_yaw = maxf(peak_yaw, yaw)
		if until < -0.65 * leg.turn_time and peak_yaw > 0.0 and yaw < 0.005 and eyes < 0.005:
			settled = true
			break
	if not eyes_first or peak_yaw < deg_to_rad(12.0) or peak_yaw > deg_to_rad(19.0) or not settled:
		_fail("Commuter did not lead with the eyes and then settle: %.1f°." % rad_to_deg(peak_yaw))
		return
	print("GSA_OTA_COMMUTER_RETURN_GLANCE_PASS")
	quit()
