extends "res://tests/city_district_furniture_smoke.gd"
func plan(city:Node)->Dictionary:
	var result:Dictionary={}
	for items in city._sector_specs.values():
		for row in items:result[row.name]=row
	return result
func _run()->void:
	change_scene_to_file("res://city/waterfront_pier_preview.tscn");await scene_changed
	var expected:=plan(current_scene)
	change_scene_to_file("res://city/port_approach_preview.tscn");await scene_changed
	var port:=plan(current_scene)
	for k in port:
		if expected.has(k) and expected[k]!=port[k]:fail("Source preview lot disagreement "+k);return
		expected[k]=port[k]
	change_scene_to_file("res://city/connected_east_preview.tscn");await scene_changed
	var city:=current_scene
	for i in 5:await physics_frame
	if expected.size()!=752 or plan(city)!=expected:fail("Combined lot inventory differs "+str([expected.size(),city._district_blocks]));return
	if city._roads.size()!=28 or city._street_fixture_count!=6644:fail("Combined road/crossing counts "+str([city._roads.size(),city._street_fixture_count]));return
	for r in city._roads:
		if r.bounds[2]>501000 and r.bounds[3]>7401000:fail("Road incorrectly extends into Serra");return
	if not pair_check(city,"CityStreetlamps",112,7.05,.09) or not pair_check(city,"CityBenches",32,11.0,.325):
		fail("Combined city furniture clearance");return
	if city.get_node("CityParkedFleet").get_child_count()!=21 or city.get_node("CityPedestrians").get_child_count()!=24:
		fail("Combined street population");return
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for enu in [[500360,7400990],[500360,7401010],[501100,7400990]]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(enu[0],enu[1],100.2),Layout.to_local(enu[0],enu[1],99)))
		if hit.is_empty() or absf(Layout.to_enu(hit.position)[2]-99.64)>.01:fail("Combined ground contact "+str(enu));return
	var missing:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(501100,7401100,100.2),Layout.to_local(501100,7401100,99)))
	if not missing.is_empty():fail("Serra region incorrectly covered");return
	var seam:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(500360,7400956,100.3),Layout.to_local(500360,7401076,100.3)))
	var outer:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(501100,7400990,100.3),Layout.to_local(501100,7401010,100.3)))
	if not seam.is_empty() or outer.is_empty():fail("Combined seam/Serra boundary incorrect");return
	print("GSA_OTA_CONNECTED_EAST_INVENTORY_PASS ",city._roads.size()," ",expected.size()," ",city._street_fixture_count," ",city._curbside_count," ",21," ",24," ",112," ",32)
	quit.call_deferred()
