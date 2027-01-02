extends "res://tests/old_center_preview_smoke.gd"
func _run()->void:
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://city-traffic-save-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE);f.store_string('{"prior":"unchanged"}');f.close()
	var digest:=FileAccess.get_sha256(sentinel)
	change_scene_to_file("res://city/city_live_traffic_preview.tscn");await scene_changed
	var city:=current_scene
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	var actors:Array=[city.get_node("CityTraffic_00"),city.get_node("CityTraffic_01")]
	var starts:Array=[actors[0].global_position,actors[1].global_position]
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal traffic preview boarding failed");return
	# Drive with opposing lane offset across the local traffic loop. The
	# camera and player are controlled normally, not placed for a render.
	var route:Array=[Vector2(122.4,-180),Vector2(122.4,-228),Vector2(124,-232),Vector2(130,-234.375),
		Vector2(180,-234.375),Vector2(238,-234.375),Vector2(350,-234.375),Vector2(356,-240),
		Vector2(358.375,-248),Vector2(358.375,-356),Vector2(358.375,-464),Vector2(362,-471),
		Vector2(370,-474.375),Vector2(480,-474.375),Vector2(590,-474.375),Vector2(596,-478),
		Vector2(601.625,-486),Vector2(601.625,-586),Vector2(596,-592),Vector2(590,-597.625),
		Vector2(490,-597.625),Vector2(484,-592),Vector2(478.375,-586),Vector2(478.375,-486)]
	for target in route:
		if not await drive(car,target,city):fail("Live city traffic drive failed");return
		if target==Vector2(480,-474.375):
			if not await capture("city-live-traffic-drive"):fail("Missing native traffic street view");return
		if target==Vector2(601.625,-586):
			if not await capture("city-live-traffic-loop"):fail("Missing native loop view");return
	for i in actors.size():
		var actor:Node3D=actors[i]
		if actor.global_position.distance_to(starts[i])<4:fail("Traffic did not travel");return
	await stop()
	await tap(KEY_E)
	for i in 110:await physics_frame
	if car.occupied or not walker.is_on_floor():fail("Normal exit failed");return
	if not await capture("city-live-traffic-walk"):fail("Missing native walker view");return
	var id:=city.get_instance_id();city=null;car=null;walker=null;actors.clear()
	RenderingServer.render_loop_enabled=true
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id) or FileAccess.get_sha256(sentinel)!=digest:fail("Traffic preview changed prior save");return
	print("GSA_OTA_CITY_LIVE_TRAFFIC_PLAY_PASS ",snappedf(_distance,.1))
	quit.call_deferred()
