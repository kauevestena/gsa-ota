extends SceneTree
func _initialize()->void:_run.call_deferred()
func fail(s:String)->void:push_error(s);quit(1)
func _run()->void:
	for scene in ["old_center_preview","port_approach_preview"]:
		if not await check(scene):return
	quit.call_deferred()

func check(scene:String)->bool:
	change_scene_to_file("res://city/"+scene+".tscn");await scene_changed
	var city:=current_scene
	for cell in city._sector_specs.keys():city._load_sector(cell)
	var meshes:Dictionary={}
	var count:=0
	for holder in city._sector_nodes.values():
		for block in holder.get_children():
			var shop:=block.get_node_or_null("CornerShopFront") as Node3D
			if shop==null:continue
			count+=1
			if shop.get_child_count()!=1:fail("Lettering added a draw node");return false
			var mesh:Mesh=shop.get_child(0).mesh
			if meshes.has(mesh.get_instance_id()):continue
			var arrays:=mesh.surface_get_arrays(0)
			var letters:=0
			for i in arrays[Mesh.ARRAY_VERTEX].size():
				var color:Color=arrays[Mesh.ARRAY_COLOR][i]
				if color.to_rgba32()!=Color("#eadfbc").to_rgba32():continue
				var p:Vector3=arrays[Mesh.ARRAY_VERTEX][i]
				if absf(absf(p.x)-4.0)>1.9 or absf(p.y-2.78)>.241 or absf(p.z-.152)>.0001 or arrays[Mesh.ARRAY_NORMAL][i].distance_to(Vector3.BACK)>.001:
					fail("Letter outside fascia");return false
				letters+=1
			if letters<200 or letters%4!=0:fail("Missing lettering vertices "+str(letters));return false
			meshes[mesh.get_instance_id()]=letters
	if meshes.size()!=(5 if scene=="port_approach_preview" else 3) or count!=(323 if scene=="port_approach_preview" else 203):fail("Shop inventory changed");return false
	var totals:Array=meshes.values();totals.sort()
	print("GSA_OTA_CITY_SHOP_LETTER_PASS ",scene," ",count," ",totals)
	return true
