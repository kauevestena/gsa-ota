extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _stock_entry(street: Node3D) -> bool:
	if street._walker.global_position.distance_squared_to(street._car.global_position) >= 3.2*3.2:
		return false
	var ray := PhysicsRayQueryParameters3D.create(street._walker.global_position,street._car.global_position+Vector3.UP*0.26)
	ray.exclude = [street._walker.get_rid(),street._car.get_rid()]
	return street.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _stock_glance(ped: Node3D, eye: Vector3, target: Vector3, exclude: RID) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(eye,target)
	ray.exclude=[exclude]
	return ped.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _run() -> void:
	change_scene_to_file("res://street/street.tscn")
	await scene_changed
	await physics_frame
	var street := current_scene as Node3D
	var ped := street.get_node("Pedestrians").get_child(0) as Node3D
	var car: Node3D = street._car
	var walker: Node3D = street._walker
	# Place a test-only solid occluder at eye height, within normal glance
	# distance. The unblocked reference rays still query the real Street.
	var blocker := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.60,1.0,0.60)
	shape.shape=box
	blocker.add_child(shape)
	street.add_child(blocker)
	blocker.global_position=car.global_position+Vector3(2.0,1.1,0.0)
	await physics_frame
	var targets: Array[RID] = [walker.get_rid(),car.get_rid()]
	var rows: Array = []
	for x in range(-12,13,2):
		for z in range(-12,13,2):
			var eye := car.global_position + Vector3(float(x)*0.4,1.60,float(z)*0.4)
			var target := car.global_position + Vector3(float(z)*0.20,0.65,float(x)*0.20)
			rows.append([eye,target])
	rows.append([blocker.global_position+Vector3(-1.4,0.0,0.0),blocker.global_position+Vector3(1.4,0.0,0.0)])
	var seen := 0
	var hits := 0
	for row: Array in rows:
		for rid: RID in targets:
			var expected := _stock_glance(ped,row[0],row[1],rid)
			if ped._attention_ray_clear(row[0],row[1],rid)!=expected:
				return _fail("Attention ray or exclusion changed")
			hits += int(not expected)
			seen += 1
	var entry_seen := 0
	var entry_blocked := 0
	var car_pos := car.global_position
	# These controlled physics positions sample the real entry helper and
	# its range gate without altering any saved state or entering a car.
	for x in range(-8,9):
		for z in range(-8,9):
			walker.global_position=car_pos+Vector3(float(x)*0.44,0.0,float(z)*0.44)
			var expected := _stock_entry(street)
			if street._can_enter_car()!=expected:
				return _fail("Entry ray changed")
			entry_seen+=1
			entry_blocked+=int(not expected)
	if hits<=0 or hits>=seen or entry_blocked<=0 or entry_blocked>=entry_seen:
		return _fail("Insufficient hit and clear cases "+str([seen,hits,entry_seen,entry_blocked]))
	print("GSA_OTA_STREET_RAY_REUSE_EXACT_PASS ",seen," ",hits," ",entry_seen," ",entry_blocked)
	if "--benchmark" in OS.get_cmdline_user_args():
		# Both branches query the same actual Street physics space; use the
		# same target RID per batch, as an ordinary pedestrian does.
		walker.global_position=car_pos+Vector3(1.5,0.0,0.0)
		var loops:=20000
		for rep in 4:
			var start:=Time.get_ticks_usec()
			var count:=0
			for i in loops:
				var row: Array=rows[i%rows.size()]
				count+=int(ped._attention_ray_clear(row[0],row[1],targets[0]))
			print("GLANCE ",Time.get_ticks_usec()-start," ",count)
		for rep in 4:
			var start:=Time.get_ticks_usec()
			var count:=0
			for i in loops:
				count+=int(street._can_enter_car())
			print("ENTRY ",Time.get_ticks_usec()-start," ",count)
	# Retire the live physics scene through the game's normal title
	# transition before quitting; a synchronous unload/quit can stall.
	var street_id := street.get_instance_id()
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for i in 4:
		await process_frame
	if is_instance_id_valid(street_id):
		return _fail("Street did not retire before process exit")
	print("GSA_OTA_STREET_RAY_REUSE_NORMAL_EXIT_PASS")
	quit.call_deferred()
func _fail(message: String) -> void:
	printerr(message)
	quit(1)
