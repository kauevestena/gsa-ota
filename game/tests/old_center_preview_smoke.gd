extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
const SurveyCar=preload("res://street/survey_car.gd")
const Title="res://Title.tscn"
const Preview="res://city/old_center_preview.tscn"
var _keys:Dictionary={}
var _distance:=0.0
var _captures:=OS.get_environment("GSA_OTA_CITY_CAPTURE")
func _initialize()->void:
	_run.call_deferred()
func key(k:Key,on:bool)->void:
	if _keys.get(k,false)==on:return
	_keys[k]=on
	var event:=InputEventKey.new()
	event.keycode=k;event.physical_keycode=k;event.pressed=on
	Input.parse_input_event(event);Input.flush_buffered_events()
func tap(k:Key)->void:
	key(k,true)
	for i in 3:await physics_frame
	key(k,false);await process_frame
func stop()->void:
	for k in [KEY_A,KEY_D,KEY_W,KEY_S]:key(k,false)
	key(KEY_SPACE,true)
	for i in 90:await physics_frame
	key(KEY_SPACE,false)
func fail(msg:String)->void:
	push_error(msg);quit(1)
func on_road(p:Vector3)->bool:
	var e:=Layout.to_enu(p)
	for row in current_scene._roads:
		if Layout.in_bounds(e[0],e[1],row.bounds):return true
	return false
func drive(car:SurveyCar,target:Vector2,city:Node)->bool:
	for tick in 2200:
		var delta:=target-Vector2(car.position.x,car.position.z)
		if delta.length_squared()<1.0:return true
		var heading:=atan2(-delta.x,-delta.y)
		var error:=angle_difference(car.rotation.y,heading)
		key(KEY_A,error>.04);key(KEY_D,error<-.04)
		var speed:=minf(clampf(delta.length()*1.1,1.5,9.0),3.0 if absf(error)>.14 else 9.0)
		key(KEY_W,car.speed<speed);key(KEY_SPACE,car.speed>speed+.55)
		var previous:=car.position
		await physics_frame
		var step:=car.position-previous
		_distance+=Vector2(step.x,step.z).length()
		if not on_road(car.position) or absf(car.position.y-.62)>.12 or not car.occupied:
			print("Off road or invalid pose ",car.position," velocity ",car.speed);return false
		if tick%60==0 and city._meters<0:return false
	print("Could not reach ",target," from ",car.position)
	return false
func capture(name:String)->bool:
	if _captures.is_empty():return true
	if DisplayServer.get_name()=="headless":return false
	RenderingServer.force_draw(true,0.0)
	var image:=root.get_texture().get_image()
	return image!=null and image.get_width()==960 and image.save_png(_captures.path_join(name+".png"))==OK
func _run()->void:
	if OS.has_feature("template"):
		var source:Script=Layout
		if source.has_source_code():fail("Expected tokenized shipped city layout");return
	var all:=Layout.road_strips()
	var roads:=Layout.clipped_roads(Layout.MVP)
	# Independent exact reference bounds; no visual-only blanket coverage.
	if all.size()!=50 or roads.size()!=9:
		fail("Unexpected source road-strip counts "+str([all.size(),roads.size()]));return
	if Layout.CITY!=[498000.0,7400000.0,502000.0,7402000.0] or Layout.sector_at(498040,7400120)!=Vector2i(-20,1):
		fail("Wrong city frame");return
	if Layout.to_local(500120,7400116)!=Vector3(120,0,-116):
		fail("ENU metre scale/orientation");return
	var check:=Layout.to_enu(Vector3(120,0,-116))
	if check!=PackedFloat64Array([500120,7400116,99.64]):
		fail("ENU round trip");return
	var h:Dictionary=roads.filter(func(r):return r.id=="east_n_120")[0]
	if h.bounds!=[500000.0,7400109.25,500500.0,7400122.75]:
		fail("Original avenue width or clipping");return
	# Use a disposable test directory provided by the verifier. The
	# preview must not rewrite even an existing marker/save-like receipt.
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://city-preview-save-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE)
	if f==null:fail("Could not create isolated receipt");return
	f.store_string('{"prior":"untouched","coords":400}')
	f.close()
	var digest:=FileAccess.get_sha256(sentinel)
	var before:=DirAccess.get_files_at("user://")
	var dirs:=DirAccess.get_directories_at("user://")
	change_scene_to_file(Title);await scene_changed
	for i in 5:await tap(KEY_TAB)
	if root.gui_get_focus_owner().name!="CityPreview":fail("Keyboard did not reach city preview");return
	await tap(KEY_ENTER)
	if current_scene==null or current_scene.scene_file_path!=Preview:await scene_changed
	var city:=current_scene
	var block_count:=0
	for cell in city._sector_specs:
		for block in city._sector_specs[cell]:
			if int(block.name.split("_")[1])<8:block_count+=1
	var old_road_count:int=Layout.clipped_roads(city.OLD_CENTER_BOUNDS).size()
	if city.scene_file_path!=Preview or block_count!=303 or old_road_count!=17 or city._district_blocks!=469 or city._roads.size()!=21:
		fail("Actual district not assembled");return
	var car:SurveyCar=city.get_node("SurveyCar")
	var walker:CharacterBody3D=city.get_node("Walker")
	RenderingServer.render_loop_enabled=false
	for i in 35:await physics_frame
	var initial_sectors:Array=city._sector_nodes.keys()
	if initial_sectors.is_empty():fail("Missing initial streamed buildings");return
	# Art is visual-only: crosswalk is one batched mesh, and each
	# provisional building retains exactly one opaque collision core.
	var initial_buildings:=0
	for cell in initial_sectors:
		for block in city._sector_nodes[cell].get_children():
			initial_buildings+=1
			var bodies:=0
			var blockers:=0
			for item in block.get_children():
				if item is StaticBody3D:bodies+=1
				if item is OccluderInstance3D:blockers+=1
			if bodies!=1 or blockers!=1:
				fail("Street art changed building collision/occlusion");return
	var crossing:=city.get_node("CityCrossingPaint")
	if city._old_center_crossing_count!=2816 or city._street_fixture_count!=4224 or crossing.get_child_count()!=1 or not crossing.get_child(0) is MeshInstance3D:
		fail("Crosswalk mesh count or layout mismatch");return
	if city._facade_detail_count!=initial_buildings:
		fail("Missing flank/rear treatment for streamed buildings");return
	print("GSA_OTA_CITY_STREET_ART_PASS ",city._old_center_crossing_count," ",initial_buildings)
	var walls:Dictionary={}
	var buildings:=0
	for cell in initial_sectors:
		for block in city._sector_nodes[cell].get_children():
			buildings+=1
			var matches:=0
			for child in block.get_children():
				if child is MeshInstance3D and child.material_override in city._wall_materials.values():
					var wall:StandardMaterial3D=child.material_override
					walls[wall.get_instance_id()]=true
					matches+=1
					if wall.roughness<.939 or wall.roughness>.941 or wall.texture_filter!=BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS or wall.uv1_triplanar:
						fail("Shared wall parameters changed");return
			if matches!=1:fail("Expected one immutable wall per block");return
	if walls.size()!=5 or buildings<40 or city._wall_materials.size()!=5:
		fail("Provisional wall materials did not share the five-color palette");return
	print("GSA_OTA_CITY_WALL_MATERIAL_REUSE_PASS ",buildings," ",walls.size())
	if not await capture("old-center-on-foot"):fail("Missing capture");return
	await tap(KEY_E)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Real door boarding failed");return
	var targets:Array=[Vector2(122.4,-180),Vector2(122.4,-228),Vector2(124,-232),
		Vector2(127,-234),Vector2(134,-236),Vector2(180,-236),Vector2(238,-236)]
	for i in targets.size():
		if not await drive(car,targets[i],city):fail("Connected avenue route failed");return
		if i==4 and not await capture("old-center-intersection"):fail("Missing intersection capture");return
	# Keep the first drive exactly, then cross the old 500 m district
	# boundary via the same avenue, reaching the new northern half.
	var first_leg:=_distance
	if first_leg<200:fail("Original route regression");return
	var path:Array=[Vector2(240,-242),Vector2(240,-300),Vector2(240,-420),
		Vector2(240,-530),Vector2(240,-650),Vector2(240,-715)]
	for target in path:
		if not await drive(car,target,city):fail("North extension crossing failed");return
	if car.position.z>-700 or _distance<650:
		fail("Did not reach the streamed north extension");return
	var active_sectors:Array=city._sector_nodes.keys()
	var loaded:=0
	var unloaded:=0
	for c in active_sectors:
		if not initial_sectors.has(c):loaded+=1
	for c in initial_sectors:
		if not active_sectors.has(c):unloaded+=1
	if loaded<1 or unloaded<1:
		fail("Actual sector streaming did not load and unload buildings");return
	print("GSA_OTA_CITY_STREAM_TRAVERSED_PASS ",loaded," ",unloaded)
	if not await capture("old-center-north"):fail("Missing north capture");return
	# Continue on an actual crossing and return via the parallel avenue.
	# Ensure original unloaded sectors are rebuilt, not only removed.
	var north_sectors:Array=city._sector_nodes.keys()
	var returning:Array=[Vector2(238,-717),Vector2(232,-718),Vector2(220,-716),
		Vector2(180,-716),Vector2(124,-716),Vector2(120,-710),Vector2(120,-690),
		Vector2(120,-570),Vector2(120,-450),Vector2(120,-330),Vector2(120,-210)]
	for target in returning:
		if not await drive(car,target,city):fail("North-to-south return failed");return
	var reloaded:=0
	for c in initial_sectors:
		if not north_sectors.has(c) and city._sector_nodes.has(c):
			reloaded+=1
	if reloaded<1 or car.position.z<-220 or _distance<1200:
		fail("Evicted buildings were not reloaded on the actual return route");return
	print("GSA_OTA_CITY_STREAM_RETURN_PASS ",reloaded)
	if city._wall_materials.size()!=5:fail("Reload changed palette cache size");return
	if not await capture("old-center-return"):fail("Missing return capture");return
	var north_distance:=_distance
	var east_leg:Array=[Vector2(120,-130),Vector2(121,-120),Vector2(124,-117),Vector2(130,-116),
		Vector2(240,-116),Vector2(360,-116),Vector2(480,-116),Vector2(600,-116),
		Vector2(720,-116),Vector2(840,-116),Vector2(900,-116)]
	for target in east_leg:
		if not await drive(car,target,city):fail("Full Old Center eastward traversal failed");return
	if car.position.x<890 or _distance-north_distance<750:
		fail("Did not drive beyond previous east boundary");return
	if not await capture("old-center-east"):fail("Missing east capture");return
	await stop()
	if _distance<2000 or city._meters<2000 or absf(car.speed)>.1:
		fail("Did not drive the full north-and-back route");return
	if not await capture("old-center-arrival"):fail("Missing arrival capture");return
	await tap(KEY_E)
	for i in 110:await physics_frame
	if car.occupied or not walker.visible or not walker.is_on_floor():
		fail("Could not leave car on the next street");return
	var start:=walker.position
	key(KEY_W,true)
	for i in 240:await physics_frame
	key(KEY_W,false)
	if walker.position.distance_to(start)<12:
		fail("Walking traversal failed");return
	if not await capture("old-center-walked"):fail("Missing on-foot arrival");return
	RenderingServer.render_loop_enabled=true
	# Let the existing footstep voices finish before releasing the scene.
	if DisplayServer.get_name()!="headless":
		var steps:=walker._footsteps as AudioStreamPlayer3D
		var deadline:=Time.get_ticks_msec()+800
		while steps!=null and steps.playing and Time.get_ticks_msec()<deadline:
			OS.delay_msec(4);await process_frame
	await tap(KEY_ESCAPE)
	if current_scene==null or current_scene.scene_file_path!=Title:await scene_changed
	if current_scene.scene_file_path!=Title or DirAccess.get_files_at("user://")!=before or DirAccess.get_directories_at("user://")!=dirs or FileAccess.get_sha256(sentinel)!=digest:
		fail("Preview touched save files or failed to return");return
	print("GSA_OTA_FULL_OLD_CENTER_LAYOUT_PASS ",all.size()," ",old_road_count," ",block_count)
	print("GSA_OTA_OLD_CENTER_TRAVERSAL_PASS ",snappedf(first_leg,.1))
	print("GSA_OTA_OLD_CENTER_NORTH_TRAVERSAL_PASS ",snappedf(north_distance,.1))
	print("GSA_OTA_OLD_CENTER_EAST_TRAVERSAL_PASS ",snappedf(_distance,.1))
	print("GSA_OTA_OLD_CENTER_SAVE_ISOLATION_PASS")
	quit()
