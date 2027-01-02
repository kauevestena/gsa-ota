extends "res://tests/old_center_preview_smoke.gd"

# Ordinary keyboard route following within the nominated 3.25 m lane,
# using lower cruise speed and more frequent targets through active traffic.
func drive_market(car:SurveyCar,target:Vector2,city:Node)->bool:
	for tick in 3800:
		var delta:=target-Vector2(car.position.x,car.position.z)
		if delta.length_squared()<.36:return true
		var heading:=atan2(-delta.x,-delta.y)
		var error:=angle_difference(car.rotation.y,heading)
		key(KEY_A,error>.025);key(KEY_D,error<-.025)
		var speed:=minf(clampf(delta.length()*1.1,1.5,6.0),2.8 if absf(error)>.14 else 6.0)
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
	change_scene_to_file("res://city/market_full_preview.tscn");await scene_changed
	var city:=current_scene
	var traffic:Array=[];var car_starts:Array=[]
	for actor in city.get_children():
		if String(actor.name).begins_with("MarketFullTraffic_"):traffic.append(actor);car_starts.append(actor.position)
	var residents:=city.get_node("MarketFullResidents")
	var people_starts:Array=[]
	for actor in residents.get_children():people_starts.append(actor.position)
	if traffic.size()!=20 or residents.get_child_count()!=40:fail("Full market population");return
	var car:=city.get_node("SurveyCar") as SurveyCar
	for i in 3:await physics_frame
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for x in [-1008.0,-1000.0,-992.0]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,1,-357.625),Vector3(x,-1,-357.625)))
		if hit.is_empty() or absf(hit.position.y-.08)>.006:fail("Full Market ground seam "+str([x,hit]));return
	print("GSA_OTA_FULL_MARKET_GROUND_PASS 3")
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal boarding failed");return
	var outbound:Array=[Vector2(122.4,-180),Vector2(122.4,-236),Vector2(122.4,-344),Vector2(118,-350),Vector2(110,-357.625)]
	for x in range(40,-1681,-80):outbound.append(Vector2(x,-357.625))
	outbound.append_array([Vector2(-1706,-357.625),Vector2(-1716,-362),Vector2(-1718.375,-370),Vector2(-1718.375,-450),Vector2(-1718.375,-530),Vector2(-1718.375,-584)])
	for target in outbound:
		if not await drive_market(car,target,city):fail("Full Market outbound "+str(car.position));return
		if target==Vector2(-120,-357.625):
			if not await capture("full-market-east-approach"):fail("East approach image");return
		if target==Vector2(-760,-357.625):
			if not await capture("full-market-hall-corridor"):fail("Hall corridor image");return
		if target==Vector2(-1080,-357.625):
			if not await capture("full-market-west-approach"):fail("West approach image");return
		if target==Vector2(-1640,-357.625):
			if not await capture("full-market-west-street"):fail("West street image");return
	await stop()
	var streamed:=0
	for cell in city._sector_nodes:
		if cell.x< -10:streamed+=1
	if streamed<10:fail("Western extension buildings not streamed");return
	var inbound:Array=[Vector2(-1714,-592),Vector2(-1706,-594.375)]
	for x in range(-1640,41,80):inbound.append(Vector2(x,-594.375))
	inbound.append_array([Vector2(110,-594.375),Vector2(116,-590),Vector2(118.375,-582),Vector2(118.375,-500),Vector2(118.375,-420),Vector2(118.375,-340),Vector2(118.375,-260),Vector2(118.375,-180)])
	for target in inbound:
		if not await drive_market(car,target,city):fail("Full Market return "+str(car.position));return
	await stop()
	for cell in city._sector_nodes:
		if cell.x< -10:fail("Far-west sectors not evicted");return
	var moved_cars:=0;var moved_people:=0
	for i in traffic.size():
		if traffic[i].position.distance_to(car_starts[i])>1:moved_cars+=1
	for i in residents.get_child_count():
		if residents.get_child(i).position.distance_to(people_starts[i])>1:moved_people+=1
	if moved_cars<18 or moved_people<36:fail("Full Market population not moving "+str([moved_cars,moved_people]));return
	print("GSA_OTA_FULL_MARKET_ROUTE_PASS ",snappedf(_distance,.1)," ",streamed," ",moved_cars," ",moved_people)
	RenderingServer.render_loop_enabled=true
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	quit.call_deferred()
