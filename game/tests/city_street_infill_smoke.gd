extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(s:String)->void:push_error(s);quit(1)
func _run()->void:
	change_scene_to_file("res://city/connected_east_preview.tscn");await scene_changed
	var expected:Dictionary={}
	for cell in current_scene._sector_specs:
		for lot:Dictionary in current_scene._sector_specs[cell]:expected[lot.name]=lot.duplicate(true)
	change_scene_to_file("res://city/city_vivid_preview.tscn");await scene_changed
	var city:=current_scene
	var all:Dictionary={};var added:Dictionary={};var southern:=0;var initial:=0;var corners:=0
	for cell in city._sector_specs:
		for lot:Dictionary in city._sector_specs[cell]:
			var at:=Layout.to_enu(lot.position)
			var b:Array=[at[0]-float(lot.width)*.5,at[1]-float(lot.depth)*.5,at[0]+float(lot.width)*.5,at[1]+float(lot.depth)*.5]
			all[lot.name]=b
			if expected.has(lot.name):
				if expected[lot.name]!=lot:fail("Prior building changed");return
			else:
				if not lot.name.begins_with("StreetInfill") or city._infill_source_excluded(cell.x,cell.y):fail("Protected sector populated");return
				var e0:float=500000.0+cell.x*100.0;var n0:float=7400000.0+cell.y*100.0
				if b[0]<e0+2-.001 or b[1]<n0+2-.001 or b[2]>e0+98+.001 or b[3]>n0+98+.001:fail("Infill crossed sector boundary");return
				if cell.y==0:southern+=1
				if lot.name.begins_with("StreetInfillCorner_"):corners+=1
				if city._sector_nodes.has(cell) and city._sector_nodes[cell].has_node(lot.name):initial+=1
				added[lot.name]=b
	if expected.size()!=752 or added.size()!=city._infill_count or all.size()!=expected.size()+added.size() or southern<25 or initial<15:
		fail("Unexpected infill inventory "+str([expected.size(),added.size(),southern,initial]));return
	for key in expected:
		if not all.has(key):fail("Missing previous building");return
	for key in added:
		var b:Array=added[key]
		for road in city._roads:
			if Layout.overlaps(b,road.bounds,3.99):fail("Road clearance compromised");return
		for other in all:
			if key!=other and Layout.overlaps(b,all[other],1.99):fail("New lot overlaps existing "+key+" "+other);return
	print("GSA_OTA_STREET_INFILL_PASS ",added.size()," ",southern," ",initial," ",all.size())
	if corners<4:fail("Too few legal street corners "+str(corners));return
	print("GSA_OTA_STREET_CORNER_INFILL_PASS ",corners)
	var eligible:=0;var populated:=0
	for y in 15:
		for x in 18:
			if (x>=10 and y>=10) or city._infill_source_excluded(x,y):continue
			eligible+=1
			if city._sector_specs.has(Vector2i(x,y)) and not city._sector_specs[Vector2i(x,y)].is_empty():populated+=1
	print("GSA_OTA_STREET_OWNED_OCCUPANCY_PASS ",populated," ",eligible)
	if populated!=eligible:fail("An eligible urban sector remains empty");return
	# Witness one present actual collision per initial infill sector.
	for i in 4:await physics_frame
	var checks:=0;var seen:Dictionary={}
	for key in added:
		var b:Array=added[key];var e:float=(b[0]+b[2])*.5;var n:float=(b[1]+b[3])*.5
		var cell:=Layout.sector_at(e,n)
		if seen.has(cell) or not city._sector_nodes.has(cell) or not city._sector_nodes[cell].has_node(key):continue
		var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(e,n,140),Layout.to_local(e,n,99.5)))
		if hit.is_empty() or Layout.to_enu(hit.position)[2]<105.0:fail("Missing building collision "+key);return
		checks+=1;seen[cell]=true
	if checks<5:fail("No loaded infill collisions");return
	print("GSA_OTA_STREET_INFILL_COLLISION_PASS ",checks)
	quit.call_deferred()
