extends "res://tests/old_center_preview_smoke.gd"
func _run()->void:
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://waterfront-preview-save-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE);f.store_string('{"prior":"untouched","waterfront":false}');f.close()
	var fingerprint:=FileAccess.get_sha256(sentinel)
	change_scene_to_file(Title);await scene_changed
	for i in 6:await tap(KEY_TAB)
	if root.gui_get_focus_owner().name!="WaterfrontPreview":fail("Keyboard did not reach city preview");return
	await tap(KEY_ENTER)
	if current_scene==null or current_scene.scene_file_path!="res://city/waterfront_preview.tscn":await scene_changed
	var city:=current_scene
	var old:=0;var east:=0
	for cell in city._sector_specs:
		for site in city._sector_specs[cell]:
			if int(site.name.split("_")[1])<8:old+=1
			else:east+=1
	if city._roads.size()!=21 or old!=303 or east!=166 or city._street_fixture_count!=4224 or city._curbside_count!=433:
		fail("Connected city inventory mismatch");return
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Normal boarding failed");return
	var targets:Array=[Vector2(122.4,-180),Vector2(122.4,-228),Vector2(124,-232),
		Vector2(127,-234),Vector2(134,-236),Vector2(180,-236),Vector2(238,-236),
		Vector2(360,-236),Vector2(480,-236),Vector2(600,-236),Vector2(720,-236),
		Vector2(840,-236),Vector2(960,-236),Vector2(1080,-236),Vector2(1200,-236),
		Vector2(1320,-236),Vector2(1430,-236),Vector2(1438,-240),Vector2(1440,-248),
		Vector2(1440,-356),Vector2(1440,-476),Vector2(1440,-596),Vector2(1440,-708),
		Vector2(1436,-714),Vector2(1428,-716),Vector2(1320,-716),Vector2(1200,-716),
		Vector2(1080,-716),Vector2(960,-716),Vector2(840,-716),Vector2(720,-716),
		Vector2(600,-716),Vector2(490,-716),Vector2(484,-710),Vector2(480,-702),
		Vector2(480,-596),Vector2(480,-476),Vector2(480,-356),Vector2(480,-248)]
	var east_seen:=false
	var interior_seen:=false
	var return_capture:=false
	var reentry_seen:=false
	for target in targets:
		if not await drive(car,target,city):fail("Original Waterfront connected grid traversal failed");return
		if target.x==1200 and target.y==-236 and not interior_seen:
			interior_seen=true
			if not await capture("waterfront-west-drive"):fail("Missing Waterfront interior street capture");return
		if target.x>=1400 and not east_seen:
			east_seen=city._sector_nodes.keys().any(func(cell):return cell.x>=12)
			if not east_seen:fail("No populated Waterfront sectors reached");return
			if not await capture("waterfront-west-edge"):fail("Missing Waterfront preview-edge capture");return
		if east_seen and target.x==1320 and target.y==-716 and not return_capture:
			return_capture=true
			if not await capture("waterfront-west-return"):fail("Missing Waterfront return street capture");return
		if east_seen and target.x<=960:reentry_seen=true
	await stop()
	if not east_seen or not interior_seen or not return_capture or not reentry_seen or _distance<2500:
		fail("Insufficient connected route");return
	var distance:=snappedf(_distance,.1)
	await tap(KEY_E)
	for i in 110:await physics_frame
	if car.occupied or not walker.is_on_floor():fail("Waterfront return exit failed");return
	RenderingServer.render_loop_enabled=true
	var old_id:=city.get_instance_id();car=null;walker=null;city=null
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(old_id) or FileAccess.get_sha256(sentinel)!=fingerprint:
		fail("Preview touched save or failed to retire");return
	print("GSA_OTA_WATERFRONT_WEST_LAYOUT_PASS 21 303 166 4224 433")
	print("GSA_OTA_WATERFRONT_WEST_TRAVERSAL_PASS ",distance)
	quit.call_deferred()
