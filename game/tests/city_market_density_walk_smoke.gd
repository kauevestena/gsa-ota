extends "res://tests/city_market_east_smoke.gd"

func _run()->void:
	change_scene_to_file("res://city/market_east_preview.tscn");await scene_changed
	var city:=current_scene
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Market density view could not board");return
	for target in [Vector2(122.4,-180),Vector2(122.4,-236),Vector2(122.4,-344),Vector2(118,-350),Vector2(110,-357.625),Vector2(40,-357.625),Vector2(-40,-357.625),Vector2(-120,-357.625),Vector2(-200,-357.625),Vector2(-280,-357.625),Vector2(-360,-357.625),Vector2(-440,-357.625)]:
		if not await drive_market(car,target,city):fail("Market normal approach");return
	await stop();await tap(KEY_E)
	for i in 110:await physics_frame
	if car.occupied or not walker.is_on_floor():fail("Market normal exit");return
	var foot:=walker.position
	key(KEY_R,true)
	for i in 52:await physics_frame
	key(KEY_R,false)
	for i in 45:await physics_frame
	if absf(angle_difference(walker._city_orbit_yaw,-PI*.5))>.18 or walker.position.distance_to(foot)>.06:fail("Market normal orbit");return
	if not await capture("market-density-walk"):fail("Market normal walking capture");return
	# Ray confirms a real solid row facade in this street, not a skyline.
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-440,2,-365),Vector3(-440,2,-380)))
	if hit.is_empty() or absf(hit.position.z+367.77)>.04:fail("Market Row physical front face "+str(hit));return
	print("GSA_OTA_MARKET_DENSITY_WALK_PASS ",snappedf(_distance,.1)," ",snappedf(hit.position.z,.01))
	RenderingServer.render_loop_enabled=true
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	quit.call_deferred()
