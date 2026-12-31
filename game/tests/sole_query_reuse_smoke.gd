extends SceneTree
const Walker=preload("res://street/walker.gd")
func _initialize()->void:
	_run.call_deferred()
func _old(w:Node3D,s:PhysicsDirectSpaceState3D,e:Vector3,g:float)->float:
	var q:=PhysicsRayQueryParameters3D.create(Vector3(e.x,g+.080,e.z),Vector3(e.x,g-.080,e.z),w.collision_mask,[w.get_rid()])
	var h:=s.intersect_ray(q)
	if h.is_empty() or h.normal.dot(Vector3.UP)<.98 or absf(h.position.y-g)>.018:return INF
	return h.position.y
func _run()->void:
	change_scene_to_file("res://street/street.tscn")
	await scene_changed
	await physics_frame
	var w:Node3D=current_scene.get_node("Walker")
	w.set_physics_process(false)
	var s:=w.get_world_3d().direct_space_state
	var p:=Vector3(1000.,10.,1000.)
	var box:=StaticBody3D.new()
	box.collision_layer=4
	var c:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(1.,.2,1.)
	c.shape=shape;box.add_child(c);current_scene.add_child(box)
	var total:=0
	var finite:=0
	var changed:=0
	var prior:Array[float]=[]
	var rows:Array[Vector3]=[]
	for x in range(-3,4):
		for z in range(-3,4):
			rows.append(p+Vector3(.4*x,0,.4*z))
	for stage in 6:
		w.collision_mask=8 if stage==3 else 4
		box.global_position=Vector3(p.x+(.8 if stage==2 else 0.),p.y-1.0-.1+(.055 if stage==5 else 0.),p.z)
		box.rotation.x=.4 if stage==4 else 0.0
		await physics_frame
		var curr:Array[float]=[]
		for e in rows:
			for g in [p.y-1.0,p.y-.95,p.y-.8]:
				var old:=_old(w,s,e,g)
				var recent:float=w._sole_floor(s,e,g)
				if old!=recent:
					push_error("sole query changed");quit(1);return
				curr.append(old)
				total+=1;finite+=int(is_finite(old))
				if not prior.is_empty():changed+=int(prior[curr.size()-1]!=old)
		prior=curr
	if finite==0 or changed==0:
		push_error("not enough physical witnesses");quit(1);return
	if "--bench" in OS.get_cmdline_user_args():
		w.collision_mask=4
		box.rotation.x=0.0
		box.global_position=Vector3(p.x,p.y-1.1,p.z)
		await physics_frame
		for cycle in 6:
			for arm in [0,1,1,0]:
				var start:=Time.get_ticks_usec()
				var hits:=0
				for i in 30000:
					var e:=rows[i%rows.size()]
					var g:=p.y-1.
					var result:float=_old(w,s,e,g) if arm==0 else w._sole_floor(s,e,g)
					hits+=int(is_finite(result))
				print("SOLE_BENCH ",arm," ",Time.get_ticks_usec()-start," ",hits)
	print("GSA_OTA_SOLE_QUERY_EXACT_PASS ",total," ",finite," ",changed)
	var street_id:=current_scene.get_instance_id()
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(street_id):
		push_error("Street did not retire");quit(1);return
	print("GSA_OTA_SOLE_QUERY_NORMAL_EXIT_PASS")
	quit.call_deferred()
