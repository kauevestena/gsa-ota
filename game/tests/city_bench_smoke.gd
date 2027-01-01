extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(msg:String)->void:push_error(msg);quit(1)
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	for i in 5:await physics_frame
	var city:=current_scene
	var benches:=city.get_node("CityBenches")
	if benches.get_child_count()!=8 or city.get_node("CityBenchSlats").multimesh.instance_count!=48 or city.get_node("CityBenchSupports").multimesh.instance_count!=16:
		fail("Missing bench art or independent bodies");return
	for bench in benches.get_children():
		var col:=bench.get_child(0) as CollisionShape3D
		var p:=Layout.to_enu(bench.position)
		var center:=500000.0+roundf((p[0]-500000.0)/120.0)*120.0
		var offset:=absf(p[0]-center)
		var near:float=offset-col.shape.size.x*.5
		var far:float=offset+col.shape.size.x*.5
		if near<10.25 or far>11.75 or absf(wrapf(p[1]-7400116.0+60,0,120)-60)<12:
			fail("Bench reduces sidewalk/frontage clearance");return
		var query:=PhysicsShapeQueryParameters3D.new();var sphere:=SphereShape3D.new();sphere.radius=.04
		query.shape=sphere;query.transform=Transform3D(Basis.IDENTITY,bench.global_position)
		var hits:Array=city.get_world_3d().direct_space_state.intersect_shape(query,8)
		if not hits.any(func(hit):return hit.collider==bench):fail("Bench collider missing");return
		var bound:=[p[0]-col.shape.size.x*.5,p[1]-col.shape.size.z*.5,p[0]+col.shape.size.x*.5,p[1]+col.shape.size.z*.5]
		for sector in city._sector_specs.values():
			for row in sector:
				var q:=Layout.to_enu(row.position)
				var envelope:=[q[0]-row.width*.5,q[1]-row.depth*.5,q[0]+row.width*.5,q[1]+row.depth*.5]
				if Layout.overlaps(bound,envelope):fail("Bench intersects provisional building");return
	print("GSA_OTA_CITY_BENCH_PASS 8 48 16 3.5")
	var id:=city.get_instance_id();city=null;benches=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):fail("Bench scene did not retire");return
	quit.call_deferred()
