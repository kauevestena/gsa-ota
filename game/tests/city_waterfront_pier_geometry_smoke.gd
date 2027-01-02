extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(reason:String)->void:push_error(reason);quit(1)
func _run()->void:
	change_scene_to_file("res://city/waterfront_pier_preview.tscn");await scene_changed
	for i in 5:await physics_frame
	var city:=current_scene
	var parent:=city.get_node("WaterfrontPier")
	var expected:={
		"OriginalPierDeck":[Vector3(95,.9,18),Layout.to_local(501930,7400448,100.3)],
		"OriginalSurveyBoatHull":[Vector3(11.5,1.8,4.2),Layout.to_local(501945,7400468,99.0)],
		"OriginalSurveyBoatStripe":[Vector3(11.6,.35,4.3),Layout.to_local(501945,7400468,99.5)],
		"OriginalSurveyBoatCabin":[Vector3(4.2,1.6,2.8),Layout.to_local(501943.8,7400468,100.2)],
		"OriginalSurveyBoatMast":[Vector3(.25,2.2,.25),Layout.to_local(501943.8,7400468,101.6)]
	}
	for label in expected:
		var mesh:=parent.get_node(label) as MeshInstance3D
		if mesh==null or mesh.mesh.size.distance_to(expected[label][0])>.001 or mesh.position.distance_to(expected[label][1])>.001:
			fail("Source pier/boat visual mismatch "+label);return
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for e in [1883.0,1930.0,1976.0]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(500000+e,7400448,110),Layout.to_local(500000+e,7400448,96)))
		if hit.is_empty() or hit.collider.get_parent()!=parent or absf(Layout.to_enu(hit.position)[2]-100.75)>.002:
			fail("Pier top not physically supported "+str(e));return
	var sea:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(501945,7400482,110),Layout.to_local(501945,7400482,96)))
	if sea.is_empty() or absf(Layout.to_enu(sea.position)[2]-97.05)>.002:
		fail("Unfinished waterfront still has surface-level land");return
	var rail:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(501930,7400448,101.2),Layout.to_local(501930,7400460,101.2)))
	if rail.is_empty() or rail.collider.get_parent()!=parent:
		fail("Provisional pier edge unguarded");return
	for r in city._roads:
		if r.bounds[2]>501860 and r.bounds[0]>501000:
			fail("New road geometry outside original grid");return
	print("GSA_OTA_WATERFRONT_PIER_GEOMETRY_PASS 5 3")
	var old:=city.get_instance_id();city=null;parent=null;space=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(old):fail("Pier city failed retirement");return
	quit.call_deferred()
