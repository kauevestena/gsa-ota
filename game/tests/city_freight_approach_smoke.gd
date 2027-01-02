extends "res://tests/old_center_preview_smoke.gd"

# Ordinary keyboard route following within the nominated 3.25 m lane,
# using lower cruise speed and more frequent targets through active traffic.
func drive_market(car:SurveyCar,target:Vector2,city:Node)->bool:
	for tick in 5000:
		var delta:=target-Vector2(car.position.x,car.position.z)
		if delta.length_squared()<.36:return true
		var heading:=atan2(-delta.x,-delta.y)
		var error:=angle_difference(car.rotation.y,heading)
		key(KEY_A,error>.025);key(KEY_D,error<-.025)
		var speed:=minf(clampf(delta.length()*1.1,1.5,8.5),2.8 if absf(error)>.14 else 8.5)
		# Slow behind ordinary traffic; oncoming cars in the other
		# lane do not affect this lane's commanded speed.
		for other in city.get_children():
			if not (String(other.name).begins_with("MarketTraffic_") or String(other.name).begins_with("MarketNorthTraffic_") or String(other.name).begins_with("MarketFullTraffic_") or String(other.name).begins_with("MarketMidblockTraffic_")):continue
			var offset:Vector3=other.position-car.position
			var ahead:=offset.dot(-car.global_basis.z)
			var lateral:=absf(offset.dot(car.global_basis.x))
			if ahead>0 and ahead<18 and lateral<1.65:
				speed=minf(speed,maxf(0.0,(ahead-5.5)*.5))
		key(KEY_W,car.speed<speed);key(KEY_SPACE,car.speed>speed+.35)
		var previous:=car.position
		await physics_frame
		var step:=car.position-previous
		_distance+=Vector2(step.x,step.z).length()
		if not on_road(car.position) or absf(car.position.y-.62)>.16 or not car.occupied:
			print("Market road or pose failed ",car.position);return false
	print("Market could not reach ",target," from ",car.position)
	return false

func _run()->void:
	change_scene_to_file("res://city/freight_approach_preview.tscn");await scene_changed
	var city:=current_scene
	var traffic:Array=[];var car_starts:Array=[]
	for actor in city.get_children():
		if String(actor.name).begins_with("MarketFullTraffic_") and int(String(actor.name).get_slice("_",1))>=5:traffic.append(actor);car_starts.append(actor.position)
	var residents:=city.get_node("MarketFullResidents")
	var people_starts:Array=[]
	var people:Array=[]
	for actor in residents.get_children():
		if int(String(actor.name).get_slice("_",1))>=5:people.append(actor);people_starts.append(actor.position)
	if traffic.size()!=16 or people.size()!=32:fail("Full market population");return
	var car:=city.get_node("SurveyCar") as SurveyCar
	for i in 3:await physics_frame
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for x in [-1008.0,-1000.0,-992.0]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,1,-1317.625),Vector3(x,-1,-1317.625)))
		if hit.is_empty() or absf(hit.position.y-.08)>.006:fail("Full Market ground seam "+str([x,hit]));return
	print("GSA_OTA_FREIGHT_APPROACH_GROUND_PASS 3")
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal boarding failed");return
	var outbound:Array=[]
	for n in range(180,1301,120):outbound.append(Vector2(122.4,-n))
	outbound.append_array([Vector2(122.4,-1304),Vector2(118,-1310),Vector2(110,-1317.625)])
	for x in range(40,-1681,-80):outbound.append(Vector2(x,-1317.625))
	outbound.append_array([Vector2(-1706,-1317.625),Vector2(-1716,-1312),Vector2(-1721.625,-1302),Vector2(-1721.625,-1220),Vector2(-1721.625,-1140),Vector2(-1721.625,-1090)])
	for target in outbound:
		if not await drive_market(car,target,city):fail("Freight outbound "+str(car.position));return
		if int(_distance/200)!=int((_distance-80)/200):print("GSA_FREIGHT_OUTBOUND_PROGRESS ",snappedf(_distance,.1)," ",car.position)
		if target==Vector2(-120,-1317.625):
			if not await capture("freight-east-approach"):fail("East approach image");return
		if target==Vector2(-1080,-1317.625):
			if not await capture("freight-central-approach"):fail("Central approach image");return
		if target==Vector2(-1640,-1317.625):
			if not await capture("freight-west-street"):fail("West street image");return
	await stop()
	var streamed:=0
	for cell in city._sector_nodes:
		if cell.x<0 and cell.y>=10:streamed+=1
	if streamed<10:fail("Western extension buildings not streamed");return
	var inbound:Array=[Vector2(-1716,-1082),Vector2(-1706,-1074.375)]
	for x in range(-1640,41,80):inbound.append(Vector2(x,-1074.375))
	inbound.append_array([Vector2(110,-1074.375),Vector2(116,-1070),Vector2(118.375,-1062)])
	for n in range(980,179,-80):inbound.append(Vector2(118.375,-n))
	for target in inbound:
		if not await drive_market(car,target,city):fail("Freight return "+str(car.position));return
		if int(_distance/200)!=int((_distance-80)/200):print("GSA_FREIGHT_RETURN_PROGRESS ",snappedf(_distance,.1)," ",car.position)
	await stop()
	for cell in city._sector_nodes:
		if cell.x<0 and cell.y>=10:fail("Freight sectors not evicted");return
	var moved_cars:=0;var moved_people:=0
	for i in traffic.size():
		if traffic[i].position.distance_to(car_starts[i])>1:moved_cars+=1
	for i in people.size():
		if people[i].position.distance_to(people_starts[i])>1:moved_people+=1
	if moved_cars<14 or moved_people<28:fail("Full Market population not moving "+str([moved_cars,moved_people]));return
	print("GSA_OTA_FREIGHT_APPROACH_ROUTE_PASS ",snappedf(_distance,.1)," ",streamed," ",moved_cars," ",moved_people)
	RenderingServer.render_loop_enabled=true
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	quit.call_deferred()
