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
			if not (String(other.name).begins_with("MarketTraffic_") or String(other.name).begins_with("MarketMidblockTraffic_")):continue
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

# Sum street-facing orthogonal lot projections at 5–13 m setback.
# Report only the existing road sides inside the owned preview.
func frontage_m(lots:Array,roads:Array)->float:
	var total:=0.0
	for road in roads:
		var b:Array=road.bounds
		var axis:int=0 if road.axis=="east" else 1;var cross:int=1-axis
		for side in [-1,1]:
			var edge:float=b[cross] if side<0 else b[cross+2]
			var low:=edge-13.0 if side<0 else edge+4.99
			var high:=edge-4.99 if side<0 else edge+13.0
			if (cross==0 and (low<499000.0 or high>500000.0)) or (cross==1 and (low<7400000.0 or high>7400500.0)):continue
			var segments:Array[Array]=[]
			for lot in lots:
				var box:Array=lot.bounds
				var face:float=box[cross+2] if side<0 else box[cross]
				if face<low or face>high:continue
				var left:=maxf(b[axis],box[axis]);var right:=minf(b[axis+2],box[axis+2])
				if left<right:segments.append([left,right])
			segments.sort_custom(func(a:Array,z:Array):return a[0]<z[0])
			var tail:float=b[axis]
			for segment in segments:
				var begin:=maxf(tail,segment[0])
				if segment[1]>begin:total+=segment[1]-begin
				tail=maxf(tail,segment[1])
	return total

func _run()->void:
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://market-menu-save-witness.json"
	var file:=FileAccess.open(sentinel,FileAccess.WRITE);file.store_string('{"prior":"unchanged"}');file.close()
	var digest:=FileAccess.get_sha256(sentinel)
	change_scene_to_file(Title);await scene_changed
	for i in 12:await tap(KEY_TAB)
	if root.gui_get_focus_owner()==null or root.gui_get_focus_owner().name!="MarketEastPreview":fail("Market title keyboard focus");return
	await tap(KEY_ENTER)
	if current_scene==null or current_scene.scene_file_path!="res://city/market_east_preview.tscn":await scene_changed
	if current_scene.scene_file_path!="res://city/market_east_preview.tscn":fail("Market title route unavailable");return
	print("GSA_OTA_MARKET_TITLE_PASS")
	var city:=current_scene
	var hall:=city.get_node_or_null("OriginalMarketHall") as Node3D
	if hall==null or not hall.position.is_equal_approx(Layout.to_local(499272,7400329,100)):fail("Original Market anchor missing");return
	if not hall.get_node("Hall").mesh.get_aabb().size.is_equal_approx(Vector3(32,6,16)) or not hall.get_node("Tower").mesh.get_aabb().size.is_equal_approx(Vector3(5.5,8,5.5)):fail("Source market dimensions changed");return
	if city._sector_specs.has(Vector2i(-8,3)):fail("Original Market reserve filled");return
	var count:=0;var cells:=0;var old:=0;var frontage:Array=[];var rows:Array=[];var all_lots:Array=[]
	for cell in city._sector_specs:
		if cell.x>=0:continue
		if cell.x< -10 or cell.y<0 or cell.y>=5:fail("Outside first Market rectangle");return
		cells+=1
		for lot in city._sector_specs[cell]:
			var pos:=Layout.to_enu(lot.position)
			var b:Array=[pos[0]-lot.width*.5,pos[1]-lot.depth*.5,pos[0]+lot.width*.5,pos[1]+lot.depth*.5]
			for road in city._market_roads:
				if Layout.overlaps(b,road.bounds,4.0):fail("Market lot crosses source road clearance");return
			var record:Dictionary={"name":lot.name,"bounds":b,"cell":[cell.x,cell.y],"height":lot.height}
			all_lots.append(record)
			if String(lot.name).begins_with("MarketFrontage_"):frontage.append(record)
			elif String(lot.name).begins_with("MarketRow_"):rows.append(record)
			else:old+=1
			count+=1
	if count!=city._market_lots or cells<45 or count<140:fail("Insufficient Market buildings "+str([count,cells]));return
	if old!=142 or frontage.size()!=city._market_frontage_lots or frontage.size()<50:fail("Market frontage density missing "+str([old,frontage.size()]));return
	if rows.size()!=city._market_row_lots or rows.size()!=369:fail("Market row density missing "+str(rows.size()));return
	for row in frontage+rows:
		for other in all_lots:
			if other.name!=row.name and Layout.overlaps(row.bounds,other.bounds,2.0):fail("Frontage overlaps "+str([row.name,other.name]));return
	print("GSA_OTA_MARKET_FRONTAGE_PASS ",old," ",frontage.size())
	print("GSA_OTA_MARKET_ROW_PASS ",rows.size())
	var baseline:=all_lots.filter(func(row):return not String(row.name).begins_with("MarketRow_"))
	var baseline_digest:=JSON.stringify(baseline).sha256_text()
	if baseline_digest!="5185979721ff81f019993f3178759f0c528e79e1d53102445592a666ebc1c108":fail("Previous Market lot inventory changed "+baseline_digest);return
	var before:=frontage_m(baseline,city._market_roads);var after:=frontage_m(all_lots,city._market_roads)
	if absf(before-1921.4)>.1 or absf(after-6042.5)>.2:fail("Market frontage length changed "+str([before,after]));return
	print("GSA_OTA_MARKET_ROAD_FRONTAGE_PASS ",snappedf(before,.1)," ",snappedf(after,.1))
	print("GSA_OTA_MARKET_INVENTORY_PASS ",count," ",cells," ",city._market_roads.size())
	var parking:=city.get_node_or_null("MarketCurbsideParking")
	if parking==null or parking.get_child_count()!=3:fail("Missing Market curbside paint");return
	for mesh in parking.get_children():
		if mesh.mesh==null or mesh.mesh.get_surface_count()!=1 or mesh.mesh.surface_get_array_len(0)<12:fail("Empty Market parking band");return
	var parked:=0
	for body in city.get_node("CityParkedFleet").get_children():
		if body.position.x>=0:continue
		if absf(body.position.y-.75)>.001 or body.get_node_or_null("ParkedCollider")==null:fail("Market parking ground/solid mismatch");return
		parked+=1
	if parked!=12 or hall.get_node_or_null("WestMarketDoor")==null:fail("Missing Market streetscape detail");return
	print("GSA_OTA_MARKET_STREETSCAPE_PASS ",parked," ",parking.get_child_count())
	var traffic:Array=[];var midtraffic:Array=[]
	for child in city.get_children():
		if String(child.name).begins_with("MarketTraffic_"):traffic.append(child)
		if String(child.name).begins_with("MarketMidblockTraffic_"):midtraffic.append(child)
	var residents:=city.get_node("MarketResidents")
	var midresidents:=city.get_node("MarketMidblockResidents")
	if traffic.size()!=8 or residents.get_child_count()!=12 or midtraffic.size()!=8 or midresidents.get_child_count()!=16:fail("Market population missing");return
	# Actual terrain must connect the source 8 cm western floor
	# without a blocking vertical edge in the local seam approach.
	for i in 3:await physics_frame
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for sample in [[-12.0,.08],[-6.0,.08],[-3.0,.04],[0.0,0.0],[3.0,0.0]]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(sample[0],1,-357.625),Vector3(sample[0],-1,-357.625)))
		if hit.is_empty() or absf(hit.position.y-sample[1])>.006:fail("Physical western seam height "+str([sample,hit]));return
	print("GSA_OTA_MARKET_SEAM_HEIGHT_PASS 5")
	var traffic_start:Array=[];var resident_start:Array=[];var midtraffic_start:Array=[];var midresident_start:Array=[]
	for actor in traffic:traffic_start.append(actor.position)
	for actor in residents.get_children():resident_start.append(actor.position)
	for actor in midtraffic:midtraffic_start.append(actor.position)
	for actor in midresidents.get_children():midresident_start.append(actor.position)
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal boarding failed");return
	for target in [Vector2(122.4,-180),Vector2(122.4,-236),Vector2(122.4,-344),Vector2(118,-350),Vector2(110,-357.625),Vector2(40,-357.625),Vector2(-40,-357.625),Vector2(-120,-357.625),Vector2(-200,-357.625),Vector2(-280,-357.625),Vector2(-360,-357.625),Vector2(-440,-357.625),Vector2(-520,-357.625),Vector2(-560,-357.625),Vector2(-600,-357.625),Vector2(-640,-357.625),Vector2(-680,-357.625),Vector2(-720,-357.625),Vector2(-730,-357.625),Vector2(-750,-357.625),Vector2(-756,-353),Vector2(-761.625,-340)]:
		if not await drive_market(car,target,city):fail("Westbound original street route failed "+str(car.position));return
		if target==Vector2(-440,-357.625):
			var storefronts:=0
			for cell in city._sector_nodes:
				if cell.x>=0:continue
				for block in city._sector_nodes[cell].get_children():
					var shop:=block.get_node_or_null("MarketShopFront") as Node3D
					if shop==null:continue
					if shop.get_child_count()!=1 or not shop.get_child(0) is MeshInstance3D:fail("Unexpected Market visual shop");return
					storefronts+=1
			if storefronts<10:fail("No streamed Market shopfronts");return
			print("GSA_OTA_MARKET_SHOPS_PASS ",storefronts)
			if not await capture("market-frontage-drive"):fail("Market normal frontage view missing");return
	await stop()
	if not await capture("market-hall-arrival"):fail("Market native capture missing");return
	# The normal third-person walking camera faces the original hall,
	# reached by keyboard driving and exiting instead of a detached view.
	await tap(KEY_E)
	for i in 110:await physics_frame
	if car.occupied or not walker.is_on_floor():fail("Market normal exit");return
	var foot:=walker.global_position
	key(KEY_R,true)
	for i in 52:await physics_frame
	key(KEY_R,false)
	for i in 45:await physics_frame
	if walker.global_position.distance_to(foot)>.06 or absf(angle_difference(walker._city_orbit_yaw,-PI*.5))>.18:fail("Market normal orbit");return
	if not await capture("market-hall-walk"):fail("Market walking view missing");return
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Market normal reboarding");return
	print("GSA_OTA_MARKET_HALL_WALK_PASS")
	var streamed:=0
	for cell in city._sector_nodes.keys():
		if cell.x<0 and city._sector_nodes[cell].get_child_count()>0:streamed+=1
	if streamed<10:fail("No streamed Market buildings");return
	for target in [Vector2(-761.625,-260),Vector2(-761.625,-132),Vector2(-756,-122),Vector2(-748,-114.375),Vector2(-680,-114.375),Vector2(-640,-114.375),Vector2(-600,-114.375),Vector2(-560,-114.375),Vector2(-520,-114.375),Vector2(-440,-114.375),Vector2(-360,-114.375),Vector2(-280,-114.375),Vector2(-200,-114.375),Vector2(-120,-114.375),Vector2(-40,-114.375),Vector2(40,-114.375),Vector2(112,-114.375),Vector2(118,-120),Vector2(122.4,-140)]:
		if not await drive_market(car,target,city):fail("Eastbound return failed "+str(car.position));return
	await stop()
	if _distance<1500:fail("Incomplete connected Market route");return
	for cell in city._sector_nodes.keys():
		if cell.x<=-6:fail("Far west sector not evicted");return
	var moved_cars:=0;var moved_people:=0
	for i in traffic.size():
		if traffic[i].position.distance_to(traffic_start[i])>1:moved_cars+=1
	for i in residents.get_child_count():
		if residents.get_child(i).position.distance_to(resident_start[i])>1:moved_people+=1
	if moved_cars<7 or moved_people<10:fail("West population did not move");return
	print("GSA_OTA_MARKET_POPULATION_PASS ",moved_cars," ",moved_people)
	var midcars:=0;var midpeople:=0
	for i in midtraffic.size():
		if midtraffic[i].position.distance_to(midtraffic_start[i])>1:midcars+=1
	for i in midresidents.get_child_count():
		if midresidents.get_child(i).position.distance_to(midresident_start[i])>1:midpeople+=1
	if midcars<7 or midpeople<14:fail("Midblock population did not move");return
	print("GSA_OTA_MARKET_MIDBLOCK_POPULATION_PASS ",midcars," ",midpeople)
	print("GSA_OTA_MARKET_CONNECTED_PASS ",snappedf(_distance,.1)," ",streamed)
	if not await capture("market-east-return"):fail("Return image missing");return
	RenderingServer.render_loop_enabled=true
	var id:=city.get_instance_id();city=null;walker=null;car=null
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id) or FileAccess.get_sha256(sentinel)!=digest:fail("Market scene retirement or save witness changed");return
	print("GSA_OTA_MARKET_SAVE_SCOPE_PASS")
	quit.call_deferred()
