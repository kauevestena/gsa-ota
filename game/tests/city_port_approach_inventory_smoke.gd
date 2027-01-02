extends "res://tests/city_district_furniture_smoke.gd"
func old_plan(city:Node)->Dictionary:
	var result:Dictionary={}
	for items in city._sector_specs.values():
		for item in items:
			if int(item.name.split("_")[2])<7:result[item.name]=item
	return result
func inside_road(e:float,n:float,roads:Array)->bool:
	for road in roads:
		var b:Array=road.bounds
		if e>=b[0]-.002 and e<=b[2]+.002 and n>=b[1]-.002 and n<=b[3]+.002:return true
	return false
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	var old:=old_plan(current_scene)
	change_scene_to_file("res://city/port_approach_preview.tscn");await scene_changed
	var city:=current_scene
	for i in 5:await physics_frame
	if old.size()!=303 or old_plan(city)!=old or city._district_blocks!=479:
		fail("Old Center retained lot geometry differs");return
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	# The old north edge must open only in the expanded preview, while
	# the new northern boundary prevents leaving the authored slice.
	var open_ray:=PhysicsRayQueryParameters3D.create(Layout.to_local(500360,7400956,100.3),Layout.to_local(500360,7401076,100.3))
	var edge_ray:=PhysicsRayQueryParameters3D.create(Layout.to_local(500600,7401490,100.3),Layout.to_local(500600,7401510,100.3))
	if not space.intersect_ray(open_ray).is_empty() or space.intersect_ray(edge_ray).is_empty():
		fail("Port seam or outer boundary collision incorrect");return
	var roads:Array=Layout.clipped_roads([500000.0,7400000.0,501000.0,7401500.0])
	if city._roads!=roads or roads.size()!=21:
		fail("Port road source differs");return
	# New lots preserve published source reserves, including the
	# separate visual harbor arch and real mission corridor spaces.
	var reserves:Array=[[500285.0,7400985.0,500315.0,7401015.0],
		[500891.0,7400900.0,500909.0,7401139.0],[500146.0,7401171.0,500174.0,7401189.0],
		[500307.0,7401272.0,500333.0,7401288.0],[500608.0,7401189.0,500752.0,7401211.0],
		[500679.6,7401319.9,500680.4,7401320.1],[500469.25,7401308.0,500490.75,7401332.0],
		[500202.0,7401346.0,500338.0,7401474.0]]
	var new_count:=0
	for items in city._sector_specs.values():
		for item in items:
			if int(item.name.split("_")[2])<7:continue
			new_count+=1
			var q:=Layout.to_enu(item.position)
			var b:Array=[q[0]-item.width*.5,q[1]-item.depth*.5,q[0]+item.width*.5,q[1]+item.depth*.5]
			for reserve in reserves:
				if Layout.overlaps(b,reserve,3.0):fail("Provisional lot overlaps original reserve");return
			for road in roads:
				if Layout.overlaps(b,road.bounds,4.0):fail("Provisional lot overlaps avenue");return
	if new_count!=176:fail("New lot count changed");return
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	var count:=0
	for holder_name in ["CityCrossingPaint","CityCurbsideParking"]:
		for child in city.get_node(holder_name).get_children():
			var mesh:Mesh=child.mesh
			for i in mesh.get_surface_count():
				var arrays:=mesh.surface_get_arrays(i)
				for vertex in arrays[Mesh.ARRAY_VERTEX]:
					var enu:=Layout.to_enu(child.global_transform*vertex)
					if not inside_road(enu[0],enu[1],roads):fail("Paint vertex outside actual roads "+str([holder_name,enu]));return
				if holder_name=="CityCurbsideParking":
					h.update(var_to_bytes([mesh.surface_get_format(i),mesh.surface_get_primitive_type(i),arrays]))
					count+=mesh.surface_get_array_len(i)
	for row in [[500160.0,7401180.0,108.5],[500320.0,7401280.0,108.0]]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(row[0],row[1],120),Layout.to_local(row[0],row[1],95)))
		if hit.is_empty() or absf(Layout.to_enu(hit.position)[2]-row[2])>.002:fail("Source warehouse physical roof height");return
	if not pair_check(city,"CityStreetlamps",64,7.05,.09) or not pair_check(city,"CityBenches",16,11.0,.325):
		fail("Port lamps or benches overlap streets or buildings");return
	for label in ["CityLampPoles","CityLampArms","CityLampHeads"]:
		if city.get_node(label).multimesh.instance_count!=64:fail("Port lamp visual count");return
	if city.get_node("CityBenchSlats").multimesh.instance_count!=96 or city.get_node("CityBenchSupports").multimesh.instance_count!=32:
		fail("Port bench visual count");return
	for kind in ["CityStreetlamps","CityBenches"]:
		var radius:=.09 if kind=="CityStreetlamps" else .325
		var half_length:=.09 if kind=="CityStreetlamps" else .8
		for body in city.get_node(kind).get_children():
			var q:=Layout.to_enu(body.position)
			if q[1]<7401000:continue
			var b:=[q[0]-radius,q[1]-half_length,q[0]+radius,q[1]+half_length]
			for reserve in reserves:
				if Layout.overlaps(b,reserve):fail("Port furniture intrudes on source reserve");return
	print("GSA_OTA_PORT_APPROACH_FURNITURE_PASS 64 16")
	# All newly populated parking bays and walking paths are within the
	# actual road-side envelope, not the through lane or source targets.
	var parked:=city.get_node("CityParkedFleet")
	var walkers:=city.get_node("CityPedestrians")
	if parked.get_child_count()!=12 or walkers.get_child_count()!=14:
		fail("Port street population count");return
	for i in range(8,12):
		var vehicle:=parked.get_child(i) as StaticBody3D
		var collider:=vehicle.get_node("ParkedCollider") as CollisionShape3D
		var half:Vector3=collider.shape.size*.5
		var q:=Layout.to_enu(vehicle.global_position)
		var is_vertical:=absf(vehicle.global_basis.z.z)>.5
		var offset:=absf(q[0]-500000.0-roundf((q[0]-500000.0)/120)*120) if is_vertical else absf(q[1]-7400116.0-roundf((q[1]-7400116.0)/120)*120)
		if offset-half.x<4.35-.002 or offset+half.x>6.75+.002:
			fail("Parked car intrudes on travel/sidewalk corridor");return
		for side in [-1,1]:
			for end in [-1,1]:
				var corner:=collider.global_transform*Vector3(side*half.x,0,end*half.z)
				var enu:=Layout.to_enu(corner)
				if not inside_road(enu[0],enu[1],roads):
					fail("Port parked collider outside painted road");return
	var start:Array=[]
	for i in range(10,14):
		var actor:=walkers.get_child(i)
		start.append(actor.position)
		var a:=Layout.to_enu(actor.start)
		var b:=Layout.to_enu(actor.finish)
		var offset:=absf(a[0]-500000.0-roundf((a[0]-500000.0)/120)*120)
		if absf(offset-8.5)>.002 or a[0]!=b[0] or absf(b[1]-a[1]-92)>.002:
			fail("New pedestrian path not confined to sidewalk");return
	RenderingServer.render_loop_enabled=false
	for tick in 600:await process_frame
	for i in range(10,14):
		var actor:=walkers.get_child(i)
		if actor.position.distance_to(start[i-10])<3 or absf(actor.position.x-actor.start.x)>.5:
			fail("Port pedestrian did not walk within own sidewalk");return
	RenderingServer.render_loop_enabled=true
	if city._street_fixture_count!=4180 or city._curbside_count!=429 or count!=80994:
		fail("Port paint counts changed");return
	var paint_hash:=h.finish().hex_encode()
	if paint_hash!="cf64ffe553774e083f84ad140ae4fb144d3a08ff43fc566e5b66e74b9e610bda":
		fail("Port paint arrays changed");return
	print("GSA_OTA_PORT_APPROACH_POPULATION_PASS 12 14")
	print("GSA_OTA_PORT_APPROACH_INVENTORY_WITNESS 21 303 176 ",city._street_fixture_count," ",city._curbside_count," ",count," ",paint_hash)
	var id:=city.get_instance_id();city=null;change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):fail("Port city failed to retire");return
	quit.call_deferred()
