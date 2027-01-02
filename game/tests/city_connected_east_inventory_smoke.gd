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
	# A wanted cell is a physical preview-domain cell, not a guarantee
	# that the cell has a generic lot. Independently brute-force the
	# clipped L-shaped grid using distance from a point to a rectangle.
	for q in [[500360.0,7400956.0],[500600.0,7401196.0],[501680.0,7400448.0]]:
		var expected_cells:Array[Vector2i]=[]
		for y in 15:
			for x in 20:
				if y>=10 and x>=10:continue
				var e0:=500000.0+x*100.0;var n0:=7400000.0+y*100.0
				var dx:float=q[0]-clampf(q[0],e0,e0+100.0)
				var dy:float=q[1]-clampf(q[1],n0,n0+100.0)
				if dx*dx+dy*dy<=380.0*380.0:expected_cells.append(Vector2i(x,y))
		if city._wanted_cells(q[0],q[1])!=expected_cells:fail("Combined wanted sectors differ");return
	print("GSA_OTA_CONNECTED_EAST_WANTED_UNION_PASS 3")
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for enu in [[500360,7400990],[500360,7401010],[501100,7400990]]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(enu[0],enu[1],100.2),Layout.to_local(enu[0],enu[1],99)))
		if hit.is_empty() or absf(Layout.to_enu(hit.position)[2]-99.64)>.01:fail("Combined ground contact "+str(enu));return
	var missing:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(501100,7401100,100.2),Layout.to_local(501100,7401100,99)))
	if not missing.is_empty():fail("Serra region incorrectly covered");return
	# The buried planar collision approach joins the unchanged visual
	# ramp at E1734 and preserves all original bridge height samples.
	for row in [[1728.0,99.64],[1732.0,99.64],[1734.0,99.64],[1737.0,99.82],[1740.0,100.0],[1780.0,102.9714286],[1810.0,105.2],[1880.0,100.0]]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(500000+row[0],7400448,111),Layout.to_local(500000+row[0],7400448,98)))
		if hit.is_empty() or absf(Layout.to_enu(hit.position)[2]-row[1])>.003:fail("Combined bridge approach height differs "+str(row));return
	print("GSA_OTA_CONNECTED_EAST_APPROACH_HEIGHT_PASS 8")
	var seam:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(500360,7400956,100.3),Layout.to_local(500360,7401076,100.3)))
	var outer:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(501100,7400990,100.3),Layout.to_local(501100,7401010,100.3)))
	if not seam.is_empty() or outer.is_empty():fail("Combined seam/Serra boundary incorrect");return
	print("GSA_OTA_CONNECTED_EAST_INVENTORY_PASS ",city._roads.size()," ",expected.size()," ",city._street_fixture_count," ",city._curbside_count," ",21," ",24," ",112," ",32)
	# The streets keep the merged signed shop art in both source districts.
	var shop_total:=0;var industrial_total:=0
	for key in expected:
		var parts:=String(key).split("_")
		if int(parts[4])==1:continue
		shop_total+=1
		if int(parts[2])>=7:industrial_total+=1
	if shop_total!=503 or industrial_total!=120:fail("Combined shop inventory");return
	for cell in city._sector_specs.keys():city._load_sector(cell)
	var loaded_shops:=0;var styles:Dictionary={}
	for holder in city._sector_nodes.values():
		for building in holder.get_children():
			var shop:Node3D=building.get_node_or_null("CornerShopFront")
			if shop==null:continue
			loaded_shops+=1
			if shop.get_child_count()!=1 or not shop.get_child(0) is MeshInstance3D:fail("Shop mesh batch changed");return
			styles[shop.get_child(0).mesh.get_instance_id()]=true
	if loaded_shops!=shop_total or styles.size()!=5:fail("Combined signed shop meshes");return
	print("GSA_OTA_CONNECTED_EAST_SHOPS_PASS ",shop_total," ",industrial_total," ",styles.size())
	quit.call_deferred()
