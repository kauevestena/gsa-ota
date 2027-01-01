extends SceneTree
const Clearance=preload("res://street/camera_clearance.gd")
func _initialize() -> void:
	_run.call_deferred()
func _stock(space: PhysicsDirectSpaceState3D,focus: Vector3,ideal: Vector3,eased: Vector3,subject: RID,clearance: float) -> Vector3:
	var ray:=PhysicsRayQueryParameters3D.create(focus,ideal,1,[subject])
	var wall:=space.intersect_ray(ray)
	if wall.is_empty() and not eased.is_equal_approx(ideal):
		ray.to=eased
		wall=space.intersect_ray(ray)
	if wall.is_empty():
		return eased
	var hit: Vector3=wall.position
	return hit.move_toward(focus,clearance)
func _run() -> void:
	change_scene_to_file("res://street/street.tscn")
	await scene_changed
	await physics_frame
	var street:=current_scene as Node3D
	var car: Node3D=street._car
	var walker: Node3D=street._walker
	var space:=street.get_world_3d().direct_space_state
	var rows:Array=[]
	var blocker:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(0.6,3.0,0.6)
	shape.shape=box;blocker.add_child(shape);street.add_child(blocker)
	blocker.global_position=car.global_position+Vector3(2.0,1.0,0)
	await physics_frame
	var center:=blocker.global_position
	for x in range(-8,9,2):
		for z in range(-8,9,2):
			var focus:=center+Vector3(x*.5,0,z*.5)
			var ideal:=focus+Vector3(0,1.95,5.8)
			rows.append([focus,ideal,ideal])
			rows.append([focus,ideal,focus+Vector3(4.0,.2,0)])
	# Deliberate primary-clear/eased-blocked and subject exclusions.
	rows.append([center-Vector3(1.2,0,0),center-Vector3(2,0,0),center+Vector3(1.2,0,0)])
	rows.append([car.global_position+Vector3(0,1.6,0),car.global_position-Vector3(0,1,0),car.global_position-Vector3(0,1,0)])
	var subjects: Array[RID]=[walker.get_rid(),car.get_rid(),blocker.get_rid()]
	var resolver_a: Clearance=walker._camera_clearance
	var resolver_b: Clearance=car._camera_clearance
	var seen:=0
	var hit:=0
	var eased_only:=0
	for stage in 2:
		for row: Array in rows:
			for subject in subjects:
				var expected:=_stock(space,row[0],row[1],row[2],subject,.22)
				if resolver_a.resolve(space,row[0],row[1],row[2],subject,.22)!=expected or resolver_b.resolve(space,row[0],row[1],row[2],subject,.24)!=_stock(space,row[0],row[1],row[2],subject,.24):
					return _fail("Camera query changed")
				seen+=2
				hit+=int(expected!=row[2])
				if expected!=row[2] and _stock(space,row[0],row[1],row[1],subject,.22)==row[1]:eased_only+=1
		blocker.global_position=center+Vector3(3.0,0,0)
		await physics_frame
	if hit==0 or eased_only==0 or hit==seen/2:return _fail("Coverage insufficient")
	print("GSA_OTA_CAMERA_QUERY_REUSE_EXACT_PASS ",seen," ",hit," ",eased_only)
	if "--benchmark" in OS.get_cmdline_user_args():
		for rep in 4:
			for fast in [false,true,true,false]:
				var sum:=Vector3.ZERO
				var start:=Time.get_ticks_usec()
				for i in 40000:
					var r: Array=rows[i%rows.size()]
					var v:=resolver_a.resolve(space,r[0],r[1],r[2],subjects[0],.22) if fast else _stock(space,r[0],r[1],r[2],subjects[0],.22)
					sum+=v
				print("CAMERA_BENCH ",fast," ",Time.get_ticks_usec()-start," ",sum)
	# Preserve the query comparison, but retire the actual scene and
	# its audio mixer before exiting the external package verifier.
	var street_id:=street.get_instance_id()
	var playbacks:Array[WeakRef]=[]
	var players:=street.find_children("*","AudioStreamPlayer",true,false)
	players.append_array(street.find_children("*","AudioStreamPlayer3D",true,false))
	for player in players:
		if player.playing:
			var playback:AudioStreamPlayback=player.get_stream_playback()
			if playback!=null:playbacks.append(weakref(playback))
	players.clear()
	street=null;car=null;walker=null;space=null;blocker=null;resolver_a=null;resolver_b=null
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(street_id):
		return _fail("Camera-query Street did not retire")
	var deadline:=Time.get_ticks_msec()+2000
	while _remaining(playbacks)>0 and Time.get_ticks_msec()<deadline:
		OS.delay_msec(10)
		await process_frame
	if _remaining(playbacks)!=0:
		return _fail("Camera-query audio did not retire before quit")
	print("GSA_OTA_CAMERA_QUERY_RETIRE_PASS")
	quit.call_deferred()
func _remaining(playbacks:Array[WeakRef])->int:
	var count:=0
	for playback in playbacks:
		if playback.get_ref()!=null:count+=1
	return count
func _fail(msg: String) -> void:
	printerr(msg)
	quit(1)
