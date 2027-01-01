extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(msg:String)->void:push_error(msg);quit(1)
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	var city:=current_scene
	var bounds:Array=city._pocket_green_bounds
	if bounds.size()!=24 or city.get_node("CityPocketGreenBorders").multimesh.instance_count!=24 or city.get_node("CityPocketGreenGrass").multimesh.instance_count!=24:
		fail("Unexpected pocket lot coverage "+str(bounds.size()));return
	for i in bounds.size():
		var b:Array=bounds[i]
		var e:float=(b[0]+b[2])*.5
		var center:=500000.0+roundf((e-500000.0)/120.0)*120.0
		if minf(absf(b[0]-center),absf(b[2]-center))<11.75:
			fail("Green lot intrudes on clear frontage");return
		for road in city._roads:
			if Layout.overlaps(b,road.bounds):fail("Green lot intrudes on road");return
		for j in range(i):
			if Layout.overlaps(b,bounds[j],.5):fail("Overlapping green lots");return
		for items in city._sector_specs.values():
			for item in items:
				var q:=Layout.to_enu(item.position)
				var envelope:=[q[0]-item.width*.5,q[1]-item.depth*.5,q[0]+item.width*.5,q[1]+item.depth*.5]
				if Layout.overlaps(b,envelope,.4):fail("Green lot intersects building");return
	for name in ["CityPocketGreenBorders","CityPocketGreenGrass"]:
		if city.get_node(name).find_children("*","CollisionObject3D",true,false).size()!=0:
			fail("Green area introduced physical collision");return

	var foliage_count:=0
	for entry in [["CityPocketPlantingBeds",48,.725,6.65],["CityPocketShrubBases",240,.4,.4],["CityPocketShrubTips",240,.25,.28]]:
		var holder:MultiMeshInstance3D=city.get_node(entry[0])
		if holder.multimesh.instance_count!=entry[1] or holder.find_children("*","CollisionObject3D",true,false).size()!=0:
			fail("Unexpected pocket planting density or collision");return
		foliage_count+=holder.multimesh.instance_count
		if DisplayServer.get_name()!="headless":
			var mesh_bounds:=holder.multimesh.mesh.get_aabb()
			for i in holder.multimesh.instance_count:
				var transform:=holder.multimesh.get_instance_transform(i)
				for corner in 8:
					var point:=transform*(mesh_bounds.position+Vector3(mesh_bounds.size.x if corner&1 else 0,mesh_bounds.size.y if corner&2 else 0,mesh_bounds.size.z if corner&4 else 0))
					var enu:=Layout.to_enu(point)
					var inside:=false
					for b in bounds:
						if enu[0]>=b[0] and enu[0]<=b[2] and enu[1]>=b[1] and enu[1]<=b[3]:
							inside=true;break
					if not inside or point.y>.46 or point.y<0:
						fail("Planting extends beyond its decorative plot");return
	if DisplayServer.get_name()!="headless":
		print("GSA_OTA_CITY_POCKET_PLANTING_NATIVE_BOUNDS_PASS ",foliage_count)
	print("GSA_OTA_CITY_POCKET_PLANTING_PASS ",foliage_count, " 3")
	print("GSA_OTA_CITY_POCKET_GREEN_PASS 24 2")
	var id:=city.get_instance_id();city=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):fail("City did not retire");return
	quit.call_deferred()
