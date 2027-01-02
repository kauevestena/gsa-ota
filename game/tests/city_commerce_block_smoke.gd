extends "res://tests/old_center_preview_smoke.gd"
func walk_to(walker:CharacterBody3D,axis:int,target:float,code:Key,limit:=2500)->bool:
	key(code,true)
	for i in limit:
		await physics_frame
		if absf(walker.position[axis]-target)<.18:
			key(code,false);await physics_frame;return true
	key(code,false);await physics_frame
	return false

func _run()->void:
	var p:="res://city/original_commerce_block.json"
	if FileAccess.get_sha256(p)!="31c363416742d70127461ef5f57868defca905e876a7566dc67cfa43aab8286e":fail("Original source fixture changed");return
	var source:Variant=JSON.parse_string(FileAccess.get_file_as_string(p))
	change_scene_to_file("res://city/commerce_connected_preview.tscn");await scene_changed
	var city:=current_scene
	var block:=city.get_node("OriginalCommerceBlock")
	var objects:=0;var solids:=0
	for row in source.objects:
		var obj:Node3D=block.get_node_or_null(row.id)
		if obj==null:fail("Missing authored object "+row.id);return
		var enu:=Layout.to_enu(obj.global_position)
		for i in 3:
			if absf(enu[i]-float(row.position_enu[i]))>.001:fail("Exact source center changed "+row.id);return
		var geom:MeshInstance3D=obj.get_node("SourceGeometry")
		var size:=geom.mesh.get_aabb().size
		if not size.is_equal_approx(Vector3(row.size_enu[0],row.size_enu[2],row.size_enu[1])):
			fail("Exact source size changed "+row.id);return
		if bool(obj.has_node("SourceCollision"))!=row.collision or obj.get_meta("source_surface_ids")!=row.surface_ids or obj.get_meta("source_tags")!=row.tags:
			fail("Original collision and provenance changed "+row.id);return
		if row.collision:
			var shape:BoxShape3D=obj.get_node("SourceCollision").get_child(0).shape
			if not shape.size.is_equal_approx(size):fail("Original physical envelope changed "+row.id);return
			solids+=1
		if row["class"]=="building_shell":
			var detail:Node3D=obj.get_node_or_null("CommerceUpperWindows")
			if detail==null or detail.get_child_count()<2 or detail.get_child_count()>4:fail("Missing batched source shell artwork "+str(detail.get_child_count() if detail!=null else -1));return
			for child in detail.get_children():
				if not child is MeshInstance3D:fail("Decorative source shell art changed collision");return
		objects+=1
	if objects!=48 or solids!=47:fail("Original inventory changed");return
	for i in 5:await physics_frame
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for sample in [[500120.0,7400059.0,100.0],[500120.0,7400063.0,99.82],[500120.0,7400067.0,99.64],[500245.0,7400030.0,99.7],[500125.0,7400035.0,101.0]]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(sample[0],sample[1],102),Layout.to_local(sample[0],sample[1],99)))
		if hit.is_empty() or absf(Layout.to_enu(hit.position)[2]-sample[2])>.005:
			fail("Physical source/connector height "+str([sample,hit]));return
	print("GSA_OTA_COMMERCE_SOURCE_GEOMETRY_PASS ",objects," ",solids," 5")
	var walker:=city.get_node("Walker") as CharacterBody3D
	RenderingServer.render_loop_enabled=false
	for i in 30:await physics_frame
	var before:=walker.position
	# Approach via the central north-south avenue and the actual
	# connected 6% approach. The survey car remains at the spawn.
	if not await walk_to(walker,2,-114,KEY_S) or not await walk_to(walker,0,120.2,KEY_A) or not await walk_to(walker,2,-55,KEY_S):
		fail("Normal keyboard walk into Commerce failed "+str(walker.position));return
	if not walker.is_on_floor() or walker.position.y-before.y<.30:fail("Did not reach authored ground height");return
	if not await capture("commerce-street-arrival"):fail("No native arrival image");return
	if not await walk_to(walker,0,124.8,KEY_D) or not await walk_to(walker,2,-39,KEY_S):
		fail("Could not approach source obstacle "+str(walker.position));return
	key(KEY_S,true)
	for i in 150:await physics_frame
	key(KEY_S,false);await physics_frame
	if walker.position.z> -35.5 or not walker.is_on_floor():
		fail("Original obstacle failed collision "+str(walker.position));return
	if not await walk_to(walker,0,121.0,KEY_A) or not await walk_to(walker,2,-28.0,KEY_S):
		fail("Could not walk around original obstacle "+str(walker.position));return
	if not await capture("commerce-street-walk"):fail("No native Commerce walking image");return
	# Ordinary on-foot orbit around the actually reached walker exposes
	# the original building front, rather than a staged detached camera.
	var foot:=walker.position
	key(KEY_Q,true)
	for i in 105:await physics_frame
	key(KEY_Q,false)
	for i in 45:await physics_frame
	var cam:=city.get_node("Camera") as Camera3D
	if absf(angle_difference(walker._city_orbit_yaw,PI))>.12 or absf(walker.position.z-foot.z)>.01 or cam.global_position.z>=walker.global_position.z-1.0:
		fail("Normal on-foot camera orbit failed");return
	if not await capture("commerce-street-facades"):fail("No normal orbit facade image");return
	print("GSA_OTA_COMMERCE_ORBIT_PASS")
	print("GSA_OTA_COMMERCE_CONNECTED_WALK_PASS ",snappedf(absf(before.z-walker.position.z),.1)," ",snappedf(walker.position.y-before.y,.01))
	RenderingServer.render_loop_enabled=true
	change_scene_to_file(Title);await scene_changed
	for i in 4:await process_frame
	quit.call_deferred()
