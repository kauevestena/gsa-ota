extends SceneTree
const Car=preload("res://street/survey_car.gd")
func _initialize()->void:
	_run.call_deferred()
func _stock(c:Node3D,space:PhysicsDirectSpaceState3D,target:Transform3D)->bool:
	var wall_check:=PhysicsShapeQueryParameters3D.new()
	wall_check.shape=c._steering_clearance
	wall_check.transform=target
	wall_check.exclude=[c.get_rid()]
	return space.intersect_shape(wall_check,1).is_empty()
func _run()->void:
	change_scene_to_file("res://street/street.tscn")
	await scene_changed
	await physics_frame
	var street:=current_scene as Node3D
	var car:Node3D=street._car
	car.set_physics_process(false)
	var space:=street.get_world_3d().direct_space_state
	var blocker:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.25,2.0,.25)
	shape.shape=box;blocker.add_child(shape);street.add_child(blocker)
	var center:=car.global_position
	var rows:Array[Transform3D]=[]
	for x in range(-3,4):
		for z in range(-3,4):
			for yaw in [-.17,0.,.17]:
				rows.append(Transform3D(Basis(Vector3.UP,yaw),center+Vector3(x*.6,0,z*.6)))
	var seen:=0
	var blocked:=0
	var changed:=0
	var previous:Array[bool]=[]
	for stage in 3:
		blocker.global_position=center+Vector3(1.3+stage*2.,.1,0)
		await physics_frame
		var now:Array[bool]=[]
		for t in rows:
			var expected:=_stock(car,space,t)
			if car._steering_open(space,t)!=expected:return _fail("Steering query changed")
			now.append(expected)
			seen+=1
			blocked+=int(not expected)
			if not previous.is_empty():changed+=int(previous[now.size()-1]!=expected)
		previous=now
	# A changed clearance shape cannot inherit the cached descriptor.
	var original:BoxShape3D=car._steering_clearance
	car._steering_clearance=BoxShape3D.new()
	car._steering_clearance.size=Vector3(.03,.03,.03)
	for t in rows:
		if car._steering_open(space,t)!=_stock(car,space,t):return _fail("Shape refresh differs")
	car._steering_clearance=original
	if blocked==0 or blocked==seen or changed==0:return _fail("Insufficient dynamic obstruction coverage")
	print("GSA_OTA_STEERING_QUERY_EXACT_PASS ",seen," ",blocked," ",changed)
	if "--bench" in OS.get_cmdline_user_args():
		for repeat in 6:
			for trial in [false,true,true,false]:
				var start:=Time.get_ticks_usec()
				var count:=0
				for i in 16000:
					var t:=rows[i%rows.size()]
					count+=int(car._steering_open(space,t) if trial else _stock(car,space,t))
				print("STEERING_BENCH ","new" if trial else "old"," ",Time.get_ticks_usec()-start," ",count)
	unload_current_scene()
	for i in 3:await process_frame
	print("GSA_OTA_STEERING_QUERY_NORMAL_EXIT_PASS")
	quit.call_deferred()
func _fail(msg:String)->void:
	push_error(msg);quit(1)
