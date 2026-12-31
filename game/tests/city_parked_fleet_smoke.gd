extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(reason:String)->void:
	push_error(reason);quit(1)
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	for i in 5:await physics_frame
	var city:=current_scene
	var fleet:=city.get_node("CityParkedFleet")
	if fleet.get_child_count()!=8:fail("Missing parked cars");return
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for car in fleet.get_children():
		var col:=car.get_node("ParkedCollider") as CollisionShape3D
		var shell:=car.get_node("ParkedShell") as MeshInstance3D
		if not car is StaticBody3D or col.shape.size!=shell.mesh.get_aabb().size:
			fail("Missing matched parked collider");return
		var half:Vector3=col.shape.size*.5
		var valid_bay:=false
		for road in city._roads:
			var b:Array=road.bounds
			var east:bool=road.axis=="east"
			var center:float=(b[1]+b[3])*.5 if east else (b[0]+b[2])*.5
			var start:=500000.0 if east else 7400116.0
			var valid:=true
			var side:=0.0
			for i in 8:
				var pt:=col.global_transform*Vector3(half.x if i&1 else -half.x,half.y if i&2 else -half.y,half.z if i&4 else -half.z)
				var p:=Layout.to_enu(pt)
				var cross:float=p[1] if east else p[0]
				var along:float=p[0] if east else p[1]
				if side==0.0:side=signf(cross-center)
				if not Layout.in_bounds(p[0],p[1],b) or absf(cross-center)<4.35 or absf(cross-center)>6.75 or side!=signf(cross-center) or absf(wrapf(along-start+60.0,0,120.0)-60.0)<12.0:
					valid=false;break
			if valid:valid_bay=true;break
		if not valid_bay:fail("Parked car escapes a marked bay: "+car.name);return
		var query:=PhysicsShapeQueryParameters3D.new()
		var probe:=SphereShape3D.new();probe.radius=.12
		query.shape=probe;query.transform=Transform3D(Basis.IDENTITY,col.global_position)
		var hits:Array[Dictionary]=space.intersect_shape(query,8)
		if not hits.any(func(hit):return hit.collider==car):fail("Parked car not physically present");return
	# Synthetic visibility canary: a ray crossing a parked midblock
	# vehicle is not equivalent to the same ray at the clear junction.
	# These are physics checks, not actual mission target or QC data.
	var mid:=fleet.get_node("CityParked_03") as StaticBody3D
	var from:=Vector3(117.45,1.0,-185.0)
	var to:=from+Vector3(-7.5,0,0)
	var blocked:=space.intersect_ray(PhysicsRayQueryParameters3D.create(from,to))
	var corner_from:=Vector3(117.45,1.0,-116.0)
	var clear:=space.intersect_ray(PhysicsRayQueryParameters3D.create(corner_from,corner_from+Vector3(-7.5,0,0)))
	if blocked.is_empty() or blocked.collider!=mid or not clear.is_empty():
		fail("Expected a blocked midblock synthetic ray and clear corner");return
	var high_from:=Vector3(117.45,1.45,-185.0)
	var high_to:=Vector3(109.95,1.55,-185.0)
	var high:=space.intersect_ray(PhysicsRayQueryParameters3D.create(high_from,high_to))
	var col:=mid.get_node("ParkedCollider") as CollisionShape3D
	var roof:float=col.global_position.y+col.shape.size.y*.5
	# The center-crossing ray is 1.49 m high. This specific
	# delivery van has a taller physical envelope; other vehicle
	# styles need separate witnesses rather than an assumed roof.
	if roof<=1.49 or high.is_empty() or high.collider!=mid:
		fail("Expected the measured delivery van to obstruct the 1.49 m synthetic ray");return
	print("GSA_OTA_CITY_PARKED_VISIBILITY_CANARY_PASS midblock=blocked corner=clear ray_height_m=1.49 roof_m=",snappedf(roof,.001)," high_ray_hits_parked=",not high.is_empty() and high.collider==mid)
	print("GSA_OTA_CITY_PARKED_FLEET_PASS 8")
	var id:=city.get_instance_id();city=null;fleet=null;space=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):fail("Parked fleet did not retire with city");return
	quit.call_deferred()
