extends "res://tests/old_center_preview_smoke.gd"
func drive_crossing(car:SurveyCar,target:float,forward:bool)->bool:
	var crossed:=false
	for i in 3500:
		if absf(car.position.x-target)<1.0:
			return crossed
		var distance:=absf(car.position.x-target)
		var sign_speed:=car.speed*(1 if forward else -1)
		var speed:=minf(clampf(distance,1.2,6.0),6.0 if forward else 3.0)
		key(KEY_W if forward else KEY_S,sign_speed<speed)
		key(KEY_SPACE,sign_speed>speed+.4)
		var previous:=car.position
		await physics_frame
		_distance+=absf(car.position.x-previous.x)
		if not car.occupied or absf(car.position.z+476)>.75 or absf(car.position.y-.62)>.12 or not car.is_on_floor():
			print("Seam contact or alignment changed ",car.position);return false
		if (previous.x<1000 and car.position.x>=1000) or (previous.x>1000 and car.position.x<=1000):
			crossed=true
			print("GSA_CITY_SEAM_CROSS ",forward," ",Layout.to_enu(car.position))
	print("Could not reach seam target ",target," from ",car.position);return false
func _run()->void:
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://seam-save-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE);f.store_string('{"prior":"unchanged"}');f.close()
	var hash:=FileAccess.get_sha256(sentinel)
	var scene:PackedScene=load("res://city/waterfront_east_preview.tscn")
	var city:=scene.instantiate()
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	car.position=Vector3(960,.67,-476);car.rotation.y=-PI/2
	walker.position=Vector3(959,.93,-474.1)
	root.add_child(city);current_scene=city
	# Independent semantic portal (radius 15 m) and original road strip.
	var road:Dictionary={}
	for r in city._roads:
		if r.id=="east_n_480":road=r;break
	if road.is_empty() or absf(road.bounds[1]-7400450.0-19.25)>.001 or not Layout.in_bounds(501000,7400476,road.bounds):
		fail("Original road and portal became conflated");return
	RenderingServer.render_loop_enabled=false
	for i in 20:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Seam test could not board");return
	if not await drive_crossing(car,1080,true):fail("Eastbound seam failed");return
	await stop()
	if not await capture("waterfront-near-portal-east"):fail("Missing native seam capture");return
	if not await drive_crossing(car,960,false):fail("Westbound seam failed");return
	await stop()
	if _distance<235:fail("Insufficient two-way seam distance");return
	print("GSA_OTA_WATERFRONT_NEAR_PORTAL_SEAM_PASS ",snappedf(_distance,.1)," 19.25")
	RenderingServer.render_loop_enabled=true
	var id:=city.get_instance_id();city=null;walker=null;car=null
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id) or FileAccess.get_sha256(sentinel)!=hash:fail("Seam preview changed prior data");return
	quit.call_deferred()
