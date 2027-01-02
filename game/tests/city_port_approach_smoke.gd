extends "res://tests/old_center_preview_smoke.gd"
func _run()->void:
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://port-approach-save-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE);f.store_string('{"prior":"untouched"}');f.close()
	var fingerprint:=FileAccess.get_sha256(sentinel)
	change_scene_to_file(Title);await scene_changed
	for i in 9:await tap(KEY_TAB)
	if root.gui_get_focus_owner()==null or root.gui_get_focus_owner().name!="PortApproachPreview":fail("Wrong title entry");return
	await tap(KEY_ENTER)
	if current_scene==null or current_scene.scene_file_path!="res://city/port_approach_preview.tscn":await scene_changed
	var city:=current_scene
	var north:=0;var old:=0
	for cell in city._sector_specs:
		for site in city._sector_specs[cell]:
			if int(site.name.split("_")[2])<7:old+=1
			else:north+=1
	if old!=303 or north<100 or city._roads.size()!=21:
		fail("Wrong port approach inventory "+str([old,north,city._roads.size()]));return
	for spec in [["port_warehouse_01",500160,7401180,104,Vector3(28,9,18)],["port_warehouse_02",500320,7401280,104,Vector3(26,8,16)]]:
		var mesh:=city.get_node(spec[0]) as MeshInstance3D
		if mesh.position!=Layout.to_local(spec[1],spec[2],spec[3]) or mesh.mesh.size!=spec[4]:
			fail("Original warehouse placement altered");return
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal boarding failed");return
	var targets:Array=[Vector2(122.4,-180),Vector2(122.4,-236),Vector2(122.4,-356),Vector2(122.4,-476),
		Vector2(122.4,-596),Vector2(122.4,-716),Vector2(122.4,-836),Vector2(122.4,-956),
		Vector2(122.4,-1076),Vector2(122.4,-1188),Vector2(124,-1192),Vector2(130,-1196),
		Vector2(180,-1196),Vector2(240,-1196),Vector2(360,-1196),Vector2(480,-1196),
		Vector2(590,-1196),Vector2(596,-1190),Vector2(600,-1182),Vector2(600,-1076),Vector2(600,-956),
		Vector2(600,-944),Vector2(600,-850),Vector2(596,-842),Vector2(590,-836),
		Vector2(480,-836),Vector2(360,-836),Vector2(250,-836),Vector2(244,-842),
		Vector2(240,-850),Vector2(240,-956),Vector2(240,-1076),Vector2(240,-1196),Vector2(240,-1304),Vector2(244,-1310),Vector2(250,-1316),
		Vector2(360,-1316),Vector2(480,-1316),Vector2(590,-1316),Vector2(596,-1310),
		Vector2(600,-1304),Vector2(600,-1208),Vector2(596,-1202),Vector2(590,-1196),
		Vector2(480,-1196),Vector2(370,-1196),Vector2(364,-1190),Vector2(360,-1182),
		Vector2(360,-1076),Vector2(360,-968),Vector2(364,-962),Vector2(370,-956),Vector2(470,-956),Vector2(476,-962),Vector2(480,-970),
		Vector2(480,-1076),Vector2(480,-1196)]
	var crossed_north:=false;var crossed_back:=false;var reentered:=false
	var facade_clear:=false;var seam_south:=false
	for target in targets:
		if not await drive(car,target,city):fail("Connected port approach drive failed");return
		if target.y<=-1076 and not crossed_north:
			crossed_north=true
			if not city._sector_nodes.keys().any(func(cell):return cell.y>=10):fail("No populated north sectors");return
			if not await capture("port-approach-drive"):fail("Missing port drive image");return
		if crossed_north and target.y>=-956:crossed_back=true
		if crossed_back and target.y<=-1076:reentered=true
		if target==Vector2(480,-1316):
			facade_clear=true
			if not await capture("port-cross-street-clearance"):fail("Missing east-west street image");return
		if facade_clear and target==Vector2(360,-968):seam_south=true
	await stop()
	if not crossed_north or not crossed_back or not reentered or not facade_clear or not seam_south or _distance<3500:
		fail("Insufficient two-way Port route");return
	if not await capture("port-approach-arrival"):fail("Missing Port arrival image");return
	await tap(KEY_E)
	for i in 110:await physics_frame
	if car.occupied or not walker.is_on_floor():fail("Could not leave Port car");return
	var origin:=walker.position
	key(KEY_W,true)
	for i in 120:await physics_frame
	key(KEY_W,false)
	if walker.position.distance_to(origin)<4 or not walker.is_on_floor():fail("No Port pedestrian traversal");return
	if not await capture("port-approach-walk"):fail("Missing Port walking image");return
	RenderingServer.render_loop_enabled=true
	var id:=city.get_instance_id();car=null;walker=null;city=null
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id) or FileAccess.get_sha256(sentinel)!=fingerprint:fail("Port preview changed save");return
	print("GSA_OTA_PORT_APPROACH_CROSS_STREET_CLEARANCE_PASS 240 108")
	print("GSA_OTA_PORT_APPROACH_LAYOUT_WITNESS ",old," ",north," ",21)
	print("GSA_OTA_PORT_APPROACH_TRAVERSAL_PASS ",snappedf(_distance,.1))
	quit.call_deferred()
