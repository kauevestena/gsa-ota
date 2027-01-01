extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(reason:String)->void:push_error(reason);quit(1)
func _run()->void:
	change_scene_to_file("res://city/waterfront_east_preview.tscn");await scene_changed
	for i in 5:await physics_frame
	var city:=current_scene
	var bridge:=city.get_node("WaterfrontBridge/SourceHeightDeckCollider") as StaticBody3D
	var space:PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	for e in [1740.0,1750.0,1780.0,1800.0,1810.0,1840.0,1870.0,1880.0]:
		var expected:=100.0+clampf(1-absf(e-1810.0)/70.0,0,1)*5.2
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(500000+e,7400448,120),Layout.to_local(500000+e,7400448,98)))
		if hit.is_empty() or hit.collider!=bridge or absf(Layout.to_enu(hit.position)[2]-expected)>.002:
			fail("Original bridge height mismatch at "+str(e)+" "+str(hit));return
	var under:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Layout.to_local(501800,7400460,101.2),Layout.to_local(501800,7400436,101.2)))
	if not under.is_empty():fail("Existing avenue obstructed under source bridge");return
	print("GSA_OTA_WATERFRONT_BRIDGE_HEIGHT_PASS 8 5.2")
	var id:=city.get_instance_id();city=null;bridge=null;space=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):fail("Bridge scene did not retire");return
	quit.call_deferred()
