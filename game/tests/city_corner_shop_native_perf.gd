extends "res://tests/old_center_preview_smoke.gd"
# Native diagnostic: identical dense test spawn and normal camera, real
# steering/boarding. Samples software backend frame intervals and actual
# visible render counts, not hardware FPS or human playtesting.
func metrics(values:Array)->Array:
	values.sort()
	return [values[floori((values.size()-1)*.5)],values[floori((values.size()-1)*.95)]]
func sample(label:String)->bool:
	RenderingServer.render_loop_enabled=true
	for i in 8:await RenderingServer.frame_post_draw
	var elapsed:Array=[];var draws:Array=[];var objects:Array=[]
	for i in 45:
		var start:=Time.get_ticks_usec()
		await process_frame
		await RenderingServer.frame_post_draw
		elapsed.append(Time.get_ticks_usec()-start)
		var count:=root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var visible_objects:=root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_OBJECTS_IN_FRAME)
		if count<=0 or visible_objects<=0:return false
		draws.append(count);objects.append(visible_objects)
	print("GSA_OTA_SHOP_NATIVE_PROFILE ",JSON.stringify({"sample":label,"frame_interval_us":metrics(elapsed),"visible_draw_calls":metrics(draws),"visible_objects":metrics(objects)}))
	if not await capture(label):return false
	RenderingServer.render_loop_enabled=false
	return true
func _run()->void:
	if DisplayServer.get_name()=="headless" or OS.get_environment("GSA_OTA_CITY_CAPTURE").is_empty():
		fail("Native renderer and isolated screenshot folder required");return
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Isolated save directory required");return
	var sentinel:="user://corner-native-profile-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE);f.store_string('{"prior":"unchanged"}');f.close()
	var hash:=FileAccess.get_sha256(sentinel)
	# Same explicit dense benchmark start as city_dense_traversal_smoke.
	# This is a test-only spawn, not a new production title or pose change.
	var scene:PackedScene=load(Preview)
	var city:=scene.instantiate()
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	car.position=Vector3(554,.67,-476);car.rotation.y=-PI/2
	walker.position=Vector3(552.7,.93,-474.1)
	root.add_child(city);current_scene=city
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal boarding failed");return
	await stop()
	if not await sample("dense-origin"):fail("No native visible stats at origin");return
	for target in [Vector2(600,-476),Vector2(720,-476)]:
		if not await drive(car,target,city):fail("Dense east route failed");return
	await stop()
	if not await sample("dense-east"):fail("No native visible stats east");return
	for target in [Vector2(834,-476),Vector2(838,-480),Vector2(840,-488),Vector2(840,-596)]:
		if not await drive(car,target,city):fail("Dense north route failed");return
	await stop()
	if not await sample("dense-north"):fail("No native visible stats north");return
	var id:=city.get_instance_id();city=null;car=null;walker=null
	RenderingServer.render_loop_enabled=true
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id) or FileAccess.get_sha256(sentinel)!=hash:
		fail("Changed isolated save or leaked city");return
	print("GSA_OTA_SHOP_NATIVE_ROUTE_PASS ",snappedf(_distance,.1))
	quit.call_deferred()
