extends "res://tests/old_center_preview_smoke.gd"

func _run()->void:
	var variant:=OS.get_environment("GSA_FRONTAGE_SHOPS")
	if variant not in ["base","candidate"]:fail("Specify shop comparison side");return
	var mode:="candidate"
	if mode not in ["base","candidate"]:fail("Specify reference or candidate");return
	var adjusted:=mode=="candidate"
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Isolated city test data required");return
	change_scene_to_file(Title);await scene_changed
	for i in 10:await tap(KEY_TAB)
	if root.gui_get_focus_owner()==null or root.gui_get_focus_owner().name!="ConnectedEastPreview":fail("Title focus");return
	await tap(KEY_ENTER)
	if current_scene==null or current_scene.scene_file_path!="res://city/city_vivid_preview.tscn":await scene_changed
	var city:=current_scene
	if city._district_blocks!=1306 or city._infill_count!=554:fail("Inventory changed");return
	# Verify exact planned envelopes for both relevant street-facing lots.
	var a:Array=city._infill_bounds["StreetInfill_6_2_2"]
	var b:Array=city._infill_bounds["StreetInfill_6_3_0"]
	if absf(a[0]-(500611.75 if adjusted else 500618.0))>.001 or absf(b[0]-(500611.75 if adjusted else 500618.775))>.001:
		fail("Frontage bounds differ");return
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal boarding failed");return
	for target in [Vector2(122.4,-176),Vector2(122.4,-226),Vector2(126,-232),Vector2(138,-234.375),Vector2(240,-234.375),Vector2(360,-234.375),Vector2(480,-234.375),Vector2(590,-234.375),Vector2(596,-240),Vector2(601.625,-248),Vector2(601.625,-282)]:
		if not await drive(car,target,city):fail("Normal approach failed");return
	await stop()
	if not await capture("shops-drive-"+variant):fail("Normal drive image");return
	await tap(KEY_E)
	for i in 110:await physics_frame
	if car.occupied or not walker.is_on_floor():fail("Normal exit");return
	# Test physical road-side wall and sidewalk clearance on both parcels.
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for lot in [a,b]:
		var n:float=(lot[1]+lot[3])*.5
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(500608,n,102),Layout.to_local(500635,n,102)))
		if hit.is_empty() or absf(Layout.to_enu(hit.position)[0]-lot[0])>.015:
			fail("Actual frontage collision mismatch "+str([lot,hit]));return
		var foot_hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(500609,n,101),Layout.to_local(500609,n,99)))
		if foot_hit.is_empty() or Layout.to_enu(foot_hit.position)[2]>100.1:fail("Sidewalk not clear");return
	# The same physical lot and wall stay in place. New storefronts are
	# street-facing visual mesh only, never survey features or colliders.
	for path in ["Sector_6_2/StreetInfill_6_2_2","Sector_6_3/StreetInfill_6_3_0"]:
		var shell:=city.get_node_or_null(path) as Node3D
		if shell==null:fail("Street-facing lot not streamed "+path);return
		var shop:=shell.get_node_or_null("AlignedShopFront") as Node3D
		if variant=="base" and shop!=null:fail("Reference unexpectedly changed");return
		if variant=="candidate":
			if shop==null or shop.get_child_count()!=1 or not shop.get_child(0) is MeshInstance3D:
				fail("No single shallow visual shop on "+path);return
			if absf(shop.global_position.x-611.75)>.022 or shop.global_transform.basis.z.normalized().dot(Vector3.LEFT)<.999:
				fail("Wrong street-facing shop plane "+str(shop.global_transform));return
			var decoration:=shop.get_child(0) as MeshInstance3D
			if decoration.mesh==null or decoration.mesh.get_surface_count()!=1 or decoration.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				fail("Shop mesh/material or shadow scope changed");return
	print("GSA_OTA_ALIGNED_SHOP_SCOPE_PASS ",variant," 2")
	# Player camera turns east using the regular Q/R input.
	var foot:=walker.position
	key(KEY_R,true)
	for i in 52:await physics_frame
	key(KEY_R,false)
	for i in 45:await physics_frame
	var cam:=city.get_node("Camera") as Camera3D
	if absf(angle_difference(walker._city_orbit_yaw,-PI*.5))>.15 or walker.position.distance_to(foot)>.05 or cam.global_position.x>=walker.global_position.x-1.0:
		fail("Actual player orbit failed");return
	if not await capture("shops-walk-"+variant):fail("Normal player view");return
	print("GSA_OTA_FRONTAGE_ALIGNMENT_PASS ",mode," ",snappedf(_distance,.1)," ",snappedf(a[0]-500600,.001)," ",snappedf(b[0]-500600,.001))
	RenderingServer.render_loop_enabled=true
	var id:=city.get_instance_id();city=null;walker=null;car=null
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):fail("City leaked");return
	quit.call_deferred()
