extends "res://tests/old_center_preview_smoke.gd"
func _run()->void:
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://vivid-city-save-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE);f.store_string('{"prior":"unchanged"}');f.close()
	var digest:=FileAccess.get_sha256(sentinel)
	change_scene_to_file(Title);await scene_changed
	for i in 10:await tap(KEY_TAB)
	if root.gui_get_focus_owner()==null or root.gui_get_focus_owner().name!="ConnectedEastPreview":fail("Primary eastern city entry");return
	await tap(KEY_ENTER)
	if current_scene==null or current_scene.scene_file_path!="res://city/city_vivid_preview.tscn":await scene_changed
	var city:=current_scene
	var car:=city.get_node("SurveyCar") as SurveyCar
	var holder:Array=city.get_children().filter(func(node):return String(node.name).begins_with("CityTraffic_"))
	var citizens:=city.get_node("CityPedestrians")
	if OS.get_environment("GSA_OTA_CITY_TEST_FULL_POSES")=="1":
		for actor in citizens.get_children():actor.city_pose_camera=null
	if holder.size()!=48 or citizens.get_child_count()!=72:fail("Vivid city inventory");return
	var distance:Array[float]=[];var previous:Array[Vector3]=[];var resident_positions:Array[Vector3]=[]
	for actor in holder:distance.append(0.0);previous.append(actor.global_position)
	for actor in citizens.get_children():resident_positions.append(actor.global_position)
	RenderingServer.render_loop_enabled=false
	var minimum:=INF
	for frame in 600:
		await physics_frame
		for index in holder.size():
			var actor=holder[index]
			var p:Vector3=actor.global_position
			distance[index]+=p.distance_to(previous[index]);previous[index]=p
			var enu:=Layout.to_enu(p)
			if not city._roads.any(func(road):return Layout.in_bounds(enu[0],enu[1],road.bounds)):
				fail("Traffic left original road "+str([index,p]));return
			for peer in actor.city_route_peers:
				if actor==peer:continue
				minimum=minf(minimum,actor.global_position.distance_to(peer.global_position))
		if frame==100 and not await capture("vivid-normal-walk"):fail("Native street capture");return
	var moved_people:=0
	for index in citizens.get_child_count():
		if citizens.get_child(index).global_position.distance_to(resident_positions[index])>1.0:moved_people+=1
	var moved_cars:=0
	for d in distance:
		if d>5.0:moved_cars+=1
	if moved_cars<46 or moved_people<68 or minimum<4.3:fail("Traffic or pedestrians stalled "+str([moved_cars,moved_people,minimum,distance]));return
	print("GSA_OTA_VIVID_MOVEMENT_PASS ",moved_cars," ",moved_people," ",snappedf(minimum,.01)," ",snappedf(distance.min(),.1))
	var states:Array=[]
	for actor in holder:states.append([actor.name,actor.global_transform,actor._distance,actor._city_speed])
	for actor in citizens.get_children():states.append([actor.name,actor.global_transform,actor._elapsed,actor._yield_rate])
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(var_to_bytes(states))
	print("GSA_OTA_VIVID_ROUTE_SHA ",hash.finish().hex_encode())
	# Ordinary entry and driving through the active first neighborhood.
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal boarding failed");return
	for target in [Vector2(122.4,-176),Vector2(122.4,-226),Vector2(126,-232),Vector2(138,-234.375),Vector2(180,-234.375),Vector2(232,-234.375),Vector2(238,-242),Vector2(241.625,-250),Vector2(241.625,-340)]:
		if not await drive(car,target,city):fail("Vivid street route failed");return
		if target==Vector2(180,-234.375) and not await capture("vivid-normal-drive"):fail("Native driving image");return
	await stop()
	await tap(KEY_E)
	for i in 110:await physics_frame
	if car.occupied:fail("Vivid street exit failed");return
	print("GSA_OTA_VIVID_DRIVE_PASS ",snappedf(_distance,.1))
	if not await capture("vivid-normal-exit"):fail("Native exit image");return
	RenderingServer.render_loop_enabled=true
	var id:=city.get_instance_id();city=null;car=null;holder.clear();citizens=null
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id) or FileAccess.get_sha256(sentinel)!=digest:fail("Vivid city leaked or changed prior save");return
	quit.call_deferred()
