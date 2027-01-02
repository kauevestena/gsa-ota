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
			if not (String(other.name).begins_with("MarketTraffic_") or String(other.name).begins_with("MarketNorthTraffic_") or String(other.name).begins_with("MarketMidblockTraffic_")):continue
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
	change_scene_to_file("res://city/market_north_preview.tscn");await scene_changed
	var city:=current_scene
	var cells:=0;var count:=0
	for cell in city._sector_specs:
		if cell.x<0 and cell.y>=5:
			cells+=1;count+=city._sector_specs[cell].size()
			if cell.x< -10 or cell.y>=10:fail("Unexpected north Market lot");return
	if count!=547 or cells!=50:fail("North Market not filled "+str([count,cells]));return
	print("GSA_OTA_NORTH_MARKET_INVENTORY_PASS ",count," ",cells," ",city._market_roads.size())
	var car:=city.get_node("SurveyCar") as SurveyCar
	for i in 3:await physics_frame
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for sample in [[-12.0,.08],[-6.0,.08],[-3.0,.04],[0.0,0.0],[3.0,0.0]]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(sample[0],1,-597.625),Vector3(sample[0],-1,-597.625)))
		if hit.is_empty() or absf(hit.position.y-sample[1])>.006:fail("North seam height "+str([sample,hit]));return
	print("GSA_OTA_NORTH_MARKET_SEAM_PASS 5")
	var traffic:Array=[];var initial:Array=[]
	for actor in city.get_children():
		if String(actor.name).begins_with("MarketNorthTraffic_"):traffic.append(actor);initial.append(actor.position)
	var residents:=city.get_node("MarketNorthResidents")
	var resident_start:Array=[]
	for actor in residents.get_children():resident_start.append(actor.position)
	if traffic.size()!=8 or residents.get_child_count()!=12:fail("New population missing");return
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal boarding failed");return
	for target in [Vector2(122.4,-180),Vector2(122.4,-236),Vector2(122.4,-356),Vector2(122.4,-476),Vector2(122.4,-584),Vector2(118,-592),Vector2(110,-597.625),Vector2(40,-597.625),Vector2(-40,-597.625),Vector2(-120,-597.625),Vector2(-200,-597.625),Vector2(-280,-597.625),Vector2(-360,-597.625),Vector2(-440,-597.625),Vector2(-520,-597.625),Vector2(-600,-597.625),Vector2(-680,-597.625),Vector2(-746,-597.625),Vector2(-756,-602),Vector2(-758.375,-610),Vector2(-758.375,-690),Vector2(-758.375,-770),Vector2(-758.375,-824)]:
		if not await drive_market(car,target,city):fail("North Market outbound "+str(car.position));return
	await stop()
	if not await capture("north-market-arrival"):fail("North Market arrival image");return
	var streamed:=0
	for cell in city._sector_nodes:
		if cell.x<0 and cell.y>=5:streamed+=1
	if streamed<10:fail("North sector streaming missing");return
	for target in [Vector2(-754,-832),Vector2(-746,-834.375),Vector2(-680,-834.375),Vector2(-600,-834.375),Vector2(-520,-834.375),Vector2(-440,-834.375),Vector2(-360,-834.375),Vector2(-280,-834.375),Vector2(-200,-834.375),Vector2(-120,-834.375),Vector2(-40,-834.375),Vector2(40,-834.375),Vector2(110,-834.375),Vector2(116,-830),Vector2(118.375,-822),Vector2(118.375,-740),Vector2(118.375,-660),Vector2(118.375,-580),Vector2(118.375,-500),Vector2(118.375,-420),Vector2(118.375,-340),Vector2(118.375,-260),Vector2(118.375,-180)]:
		if not await drive_market(car,target,city):fail("North Market return "+str(car.position));return
	await stop()
	for cell in city._sector_nodes:
		if cell.x<=-6 and cell.y>=5:fail("North sectors not evicted");return
	var moved:=0
	for i in traffic.size():
		if traffic[i].position.distance_to(initial[i])>1:moved+=1
	if moved<7:fail("North traffic did not move");return
	var people:=0
	for i in residents.get_child_count():
		if residents.get_child(i).position.distance_to(resident_start[i])>1:people+=1
	if people<10:fail("North pedestrian movement missing");return
	print("GSA_OTA_NORTH_MARKET_ROUTE_PASS ",snappedf(_distance,.1)," ",streamed," ",moved," ",people)
	RenderingServer.render_loop_enabled=true
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	quit.call_deferred()
