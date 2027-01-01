extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(s:String)->void:push_error(s);quit(1)
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	var city:=current_scene
	for sector in city._sector_specs.keys():city._load_sector(sector)
	var records:Dictionary={}
	var ids:Dictionary={}
	for holder in city._sector_nodes.values():
		for block in holder.get_children():
			var art:Node3D=block.get_node_or_null("ProvisionalShopfront")
			if art==null:continue
			var canvas:=art.get_node("CanvasAwning") as MeshInstance3D
			var fascia:=art.get_node("AwningFascia") as MeshInstance3D
			var label:=art.get_node("OriginalFictionalShopLabel") as Label3D
			if art.find_children("*","CollisionObject3D",true,false).size()!=0 or art.get_child_count()!=4 or not city.SHOPFRONTS.has(str(block.name)):
				fail("Art changes physical survey geometry");return
			var detail:=art.get_node("WindowAndDoorTrim") as Node3D
			if detail.get_child_count()!=4 or detail.find_children("*","CollisionObject3D",true,false).size()!=0:
				fail("Shop trim must retain exactly four bounded visual material-height batches");return
			var triangles:=0
			for visual in detail.get_children():
				if not visual is MeshInstance3D:
					fail("Shop window trim is not visual-only");return
				var bounds:AABB=visual.mesh.get_aabb()
				for i in 8:
					var world:Vector3=visual.global_transform*(bounds.position+Vector3(bounds.size.x if i&1 else 0,bounds.size.y if i&2 else 0,bounds.size.z if i&4 else 0))
					var enu:=Layout.to_enu(world)
					if world.y<.60 or world.y>2.62 or absf(enu[1]-7400236.0)<10.25:
						fail("Window/door trim outside public frontage");return
				for surf in visual.mesh.get_surface_count():
					var count:int=visual.mesh.surface_get_array_index_len(surf)
					triangles+=(count if count>0 else visual.mesh.surface_get_array_len(surf))/3
			if triangles!=264:
				fail("Unexpected bounded shop trim triangles "+str(triangles));return
			var low:=INF
			var near:=INF
			for mesh in [canvas,fascia]:
				var bounds:AABB=mesh.mesh.get_aabb()
				for i in 8:
					var world:Vector3=mesh.global_transform*(bounds.position+Vector3(bounds.size.x if i&1 else 0,bounds.size.y if i&2 else 0,bounds.size.z if i&4 else 0))
					low=minf(low,world.y)
					var enu:=Layout.to_enu(world)
					near=minf(near,absf(enu[1]-7400236.0))
			if low<2.4 or near<10.25 or label.text!=city.SHOPFRONTS[str(block.name)][0]:
				fail("Awning outside human-scaled frontage");return
			records[str(block.name)]=[low,near,label.text,block.get_parent().name]
			ids[str(block.name)]=art.get_instance_id()
	if records.size()!=6:fail("Missing six fictional shops");return
	# Evict and reload one selected sector; no floating sign or duplicate.
	var cell:Vector2i
	for k in city._sector_nodes.keys():
		if city._sector_nodes[k].find_child("ProvisionalShopfront",true,false)!=null:cell=k;break
	var old:Node3D=city._sector_nodes[cell]
	var old_id:=old.get_instance_id();city._sector_nodes.erase(cell);old.free()
	city._load_sector(cell)
	if is_instance_id_valid(old_id):fail("Shop sector failed retirement");return
	var replacement:Node3D=city._sector_nodes[cell]
	var recovered:=0
	for b in replacement.get_children():
		var art:=b.get_node_or_null("ProvisionalShopfront")
		if art!=null:
			if is_instance_id_valid(ids[str(b.name)]) or art.get_node("OriginalFictionalShopLabel").text!=records[str(b.name)][2]:
				fail("Shop reload changed label or retained old node");return
			recovered+=1
	if recovered<1:fail("No recovered shop");return
	print("GSA_OTA_CITY_SHOPFRONT_PASS 6 ",recovered)
	var id:=city.get_instance_id();city=null;replacement=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):fail("Shop city failed retirement");return
	quit.call_deferred()
