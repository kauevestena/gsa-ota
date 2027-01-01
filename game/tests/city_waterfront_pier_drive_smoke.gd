extends "res://tests/old_center_preview_smoke.gd"
func floor_at(e:float)->float:
	if e>=1740 and e<=1880:return .36+clampf(1-absf(e-1810)/70,0,1)*5.2
	if e>=1734 and e<1740:return .36*(e-1734)/6
	if e>1880 and e<=1882.5:return .36+.75*(e-1880)/2.5
	if e>1882.5:return 1.11
	return 0.0
func drive_bridge(car:SurveyCar,target:Vector2)->bool:
	for tick in 2500:
		var delta:=target-Vector2(car.position.x,car.position.z)
		if delta.length_squared()<1.0:return true
		var heading:=atan2(-delta.x,-delta.y)
		var error:=angle_difference(car.rotation.y,heading)
		key(KEY_A,error>.025);key(KEY_D,error<-.025)
		var speed:=minf(clampf(delta.length()*1.1,1.5,7.0),2.5 if absf(error)>.14 else 7.0)
		key(KEY_W,car.speed<speed);key(KEY_SPACE,car.speed>speed+.45)
		var previous:=car.position
		await physics_frame
		var step:=car.position-previous;_distance+=Vector2(step.x,step.z).length()
		# The upright 3.82 m collision box contacts the transition ahead
		# of its center. Compare its longitudinal footprint, not a point
		# vehicle at the steeper provisional 2.5 m pier connector.
		var high:=maxf(floor_at(car.position.x),maxf(floor_at(car.position.x-1.91),floor_at(car.position.x+1.91)))
		var low:=minf(floor_at(car.position.x),minf(floor_at(car.position.x-1.91),floor_at(car.position.x+1.91)))
		if not car.occupied or absf(car.position.z+448)>3 or car.position.y<low+.50 or car.position.y>high+.80:
			print("Invalid bridge drive pose ",car.position," floor ",floor_at(car.position.x));return false
	print("Could not reach ",target," from ",car.position)
	return false
func _run()->void:
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://pier-save-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE);f.store_string('{"prior":"unchanged"}');f.close()
	var hash:=FileAccess.get_sha256(sentinel)
	# Only the initial cold spawn is positioned by the test. Boarding,
	# traversal, grade changes and braking use actual normal key input.
	var scene:PackedScene=load("res://city/waterfront_pier_preview.tscn")
	var city:=scene.instantiate()
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	car.position=Vector3(1680,.67,-448);car.rotation.y=-PI/2
	walker.position=Vector3(1679,.93,-446.1)
	root.add_child(city);current_scene=city
	RenderingServer.render_loop_enabled=false
	for i in 20:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Bridge test could not board");return
	var max_height:=0.0
	for e in [1720,1740,1780,1810,1840,1880,1890,1930,1960]:
		if not await drive_bridge(car,Vector2(e,-448)):fail("Bridge key drive failed");return
		max_height=maxf(max_height,car.position.y)
		if e==1930 and not await capture("waterfront-pier-drive"):fail("Missing bridge capture");return
	await stop()
	if _distance<278 or max_height<5.8 or absf(car.position.y-1.73)>.15:fail("Bridge summit or descent missing");return
	print("GSA_OTA_WATERFRONT_PIER_DRIVE_PASS ",snappedf(_distance,.1)," ",snappedf(max_height,.01))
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
		if not await capture("waterfront-pier-overview"):fail("Missing native pier overview");return
		root.use_occlusion_culling=prior_occlusion
		paused=false
		review.queue_free()
	RenderingServer.render_loop_enabled=true
	var id:=city.get_instance_id();city=null;walker=null;car=null
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id) or FileAccess.get_sha256(sentinel)!=hash:fail("Bridge preview changed prior data");return
	quit.call_deferred()
