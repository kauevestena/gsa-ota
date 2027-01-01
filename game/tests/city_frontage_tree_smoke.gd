extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(msg:String)->void:push_error(msg);quit(1)
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	for i in 5:await physics_frame
	var city:=current_scene
	var trees:=city.get_node("CityFrontageTrees")
	if trees.get_child_count()!=16 or city.get_node("CityTreePlanters").multimesh.instance_count!=16 or city.get_node("CityTreeTrunks").multimesh.instance_count!=16 or city.get_node("CityTreeDarkCrowns").multimesh.instance_count!=16 or city.get_node("CityTreeLightCrowns").multimesh.instance_count!=16 or city.get_node("CityTreeSoil").multimesh.instance_count!=16 or city.get_node("CityTreeMidCrowns").multimesh.instance_count!=16 or city.get_node("CityTreeBranches").multimesh.instance_count!=32:
		fail("Missing tree art or independent bodies");return
	for tree in trees.get_children():
		var col:=tree.get_child(0) as CollisionShape3D
		var p:=Layout.to_enu(tree.position)
		var center:=500000.0+roundf((p[0]-500000.0)/120.0)*120.0
		var offset:=absf(p[0]-center)
		var near:float=offset-col.shape.radius
		var far:float=offset+col.shape.radius
		if near<10.25 or far>11.75 or absf(wrapf(p[1]-7400116.0+60,0,120)-60)<12:
			fail("Tree reduces sidewalk/frontage clearance");return
		var query:=PhysicsShapeQueryParameters3D.new();var sphere:=SphereShape3D.new();sphere.radius=.04
		query.shape=sphere;query.transform=Transform3D(Basis.IDENTITY,tree.global_position)
		var hits:Array=city.get_world_3d().direct_space_state.intersect_shape(query,8)
		if not hits.any(func(hit):return hit.collider==tree):fail("Tree collider missing");return
		var bound:=[p[0]-col.shape.radius,p[1]-col.shape.radius,p[0]+col.shape.radius,p[1]+col.shape.radius]
		for sector in city._sector_specs.values():
			for row in sector:
				var q:=Layout.to_enu(row.position)
				var envelope:=[q[0]-row.width*.5,q[1]-row.depth*.5,q[0]+row.width*.5,q[1]+row.depth*.5]
				if Layout.overlaps(bound,envelope):fail("Tree intersects provisional building");return
	# Dummy renderer cannot return real MultiMesh transforms; require
	# these precise geometry checks in the native render lane.
	if DisplayServer.get_name()!="headless":
		for name in ["CityTreeDarkCrowns","CityTreeLightCrowns","CityTreeMidCrowns"]:
			var batch:MultiMeshInstance3D=city.get_node(name)
			if batch.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON:fail("Crown shadow missing");return
			var bounds:=batch.multimesh.mesh.get_aabb()
			for i in batch.multimesh.instance_count:
				var transform:=batch.multimesh.get_instance_transform(i)
				for corner in 8:
					var point:=transform*(bounds.position+Vector3(bounds.size.x if corner&1 else 0,bounds.size.y if corner&2 else 0,bounds.size.z if corner&4 else 0))
					var offset:=absf(point.x-roundf(point.x/120.0)*120.0)
					if point.y<2.4 or offset<6.75 or offset>11.75:
						fail("Crown enters pedestrian/lot envelope "+str([name,transform,bounds,point]));return
		print("GSA_OTA_CITY_FRONTAGE_TREE_NATIVE_CLEARANCE_PASS 48")
	print("GSA_OTA_CITY_FRONTAGE_TREE_PASS 16 7 3.5")
	var id:=city.get_instance_id();city=null;trees=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):fail("Tree scene did not retire");return
	quit.call_deferred()
