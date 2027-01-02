extends "res://tests/city_waterfront_pier_connected_smoke.gd"
func _run()->void:
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://connected-east-save-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE);f.store_string('{"prior":"unchanged"}');f.close()
	var hash:=FileAccess.get_sha256(sentinel)
	# This witness uses the ordinary title and car spawn, then the
	# connected street grid and the same provisional bridge approach.
	change_scene_to_file(Title);await scene_changed
	for i in 10:await tap(KEY_TAB)
	if root.gui_get_focus_owner()==null or root.gui_get_focus_owner().name!="ConnectedEastPreview":
		fail("Keyboard did not reach lively connected city menu");return
	await tap(KEY_ENTER)
	if current_scene==null or current_scene.scene_file_path!="res://city/city_vivid_preview.tscn":await scene_changed
	var city:=current_scene
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal boarding failed");return
	# On the eastern through avenue use the correct eastbound lane,
	# 1.625 m from the centerline; the old neutral centerline is no
	# longer a valid route when there is opposing ordinary traffic.
	var route:Array=[Vector2(122.4,-180),Vector2(122.4,-236),Vector2(122.4,-356),Vector2(122.4,-476),
		Vector2(122.4,-596),Vector2(122.4,-716),Vector2(122.4,-836),Vector2(122.4,-956),
		Vector2(122.4,-1076),Vector2(122.4,-1188),Vector2(124,-1192),Vector2(130,-1196),
		Vector2(180,-1196),Vector2(240,-1196),Vector2(360,-1196),Vector2(480,-1196),
		Vector2(590,-1196),Vector2(596,-1190),Vector2(600,-1182),Vector2(600,-1076),Vector2(600,-956),
		Vector2(600,-836),Vector2(600,-716),Vector2(600,-596),Vector2(600,-476),Vector2(600,-356),
		Vector2(600,-248),Vector2(604,-242),Vector2(610,-234.375),Vector2(720,-234.375),
		Vector2(840,-234.375),Vector2(960,-234.375),Vector2(1080,-234.375),Vector2(1200,-234.375),
		Vector2(1320,-234.375),Vector2(1440,-234.375),Vector2(1560,-234.375),Vector2(1670,-234.375),
		Vector2(1676,-240),Vector2(1680,-248),Vector2(1680,-356),Vector2(1680,-438),
		Vector2(1680,-444),Vector2(1684,-448)]
	var port_crossed:=false
	var seam_back:=false
	for target in route:
		if not await drive(car,target,city):fail("Connected eastern city drive failed");return
		if target==Vector2(122.4,-1076):
			port_crossed=true
			var northern:=0
			for cell in city._sector_nodes.keys():
				if cell.y>=10 and city._sector_nodes[cell].get_child_count()>0:northern+=1
			if northern<8:fail("Port was reached without streamed buildings");return
			print("GSA_OTA_LIVELY_EAST_PORT_STREAM_PASS ",northern)
			if not await capture("lively-east-port"):fail("Missing connected Port image");return
		if target==Vector2(600,-956):
			seam_back=true
			if not await capture("lively-east-return"):fail("Missing connected seam return image");return
	if not port_crossed or not seam_back:fail("Port seam was not crossed both ways");return
	var approach_distance:=_distance
	var max_height:=0.0
	for e in [1720,1740,1780,1810,1840,1880,1890,1930,1960]:
		if not await drive_bridge(car,Vector2(e,-448)):fail("Bridge key drive failed");return
		max_height=maxf(max_height,car.position.y)
		if e==1930 and not await capture("lively-east-pier-drive"):fail("Missing bridge capture");return
	await stop()
	for cell in city._sector_nodes.keys():
		if cell.y>=10:fail("Remote Port buildings were not evicted");return
	print("GSA_OTA_LIVELY_EAST_PORT_EVICTION_PASS")
	if _distance-approach_distance<270 or approach_distance<3500 or max_height<5.8 or absf(car.position.y-1.73)>.15:fail("Bridge summit or descent missing");return
	print("GSA_OTA_LIVELY_EAST_DRIVE_PASS ",snappedf(_distance,.1)," ",snappedf(approach_distance,.1)," ",snappedf(max_height,.01))
	# Optional native overview uses a test-only camera after the actual
	# route; the normal drive capture above remains an independent witness.
	if not _captures.is_empty():
		var review:=Camera3D.new();city.add_child(review)
		review.global_position=Layout.to_local(501960,7400478,113)
		review.look_at(Layout.to_local(501880,7400448,100.5))
		review.fov=67;review.far=530;review.make_current()
		# Isolate the review camera from the old driving occlusion state;
		# ordinary route images and all gameplay settings stay unchanged.
		paused=true
		var prior_occlusion:=root.use_occlusion_culling
		root.use_occlusion_culling=false
		RenderingServer.render_loop_enabled=true
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		if not await capture("lively-east-pier-overview"):fail("Missing native pier overview");return
		root.use_occlusion_culling=prior_occlusion
		paused=false
		review.queue_free()
	RenderingServer.render_loop_enabled=true
	var id:=city.get_instance_id();city=null;walker=null;car=null
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id) or FileAccess.get_sha256(sentinel)!=hash:fail("Bridge preview changed prior data");return
	quit.call_deferred()
