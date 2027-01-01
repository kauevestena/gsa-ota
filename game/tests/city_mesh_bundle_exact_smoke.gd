extends SceneTree
func _initialize()->void:
	_run.call_deferred()
func signature(city:Node)->Dictionary:
	var result:Dictionary={}
	for holder in city._sector_nodes.values():
		for building in holder.get_children():
			var records:Array=[building.transform]
			for child in building.get_children():
				if child is MeshInstance3D:
					var material:=child.material_override as StandardMaterial3D
					var arrays:Array=[]
					for surface in child.mesh.get_surface_count():
						arrays.append(child.mesh.surface_get_arrays(surface))
					records.append([child.transform,child.cast_shadow,material.albedo_color,material.uv1_scale,material.roughness,arrays])
				elif child is StaticBody3D:
					var shape:=child.get_child(0) as CollisionShape3D
					records.append([child.transform,child.collision_layer,child.collision_mask,shape.transform,shape.shape.size])
				elif child is OccluderInstance3D:
					records.append([child.transform,child.occluder.size])
			var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(records))
			var digest:=h.finish().hex_encode()
			result[str(building.name)]=digest

	return result
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	RenderingServer.render_loop_enabled=false
	var city:=current_scene
	for cell in city._sector_specs.keys():city._load_sector(cell)
	var before:=signature(city)
	var ids:Dictionary={}
	var bodies:=0;var occluders:=0
	for holder in city._sector_nodes.values():
		for building in holder.get_children():
			for child in building.get_children():
				var resource:Resource
				if child is StaticBody3D:
					resource=child.get_child(0).shape;bodies+=1
				elif child is OccluderInstance3D:
					resource=child.occluder;occluders+=1
				if resource==null:continue
				var id:=resource.get_instance_id()
				if ids.has(id):push_error("Collision or occluder shared");quit(1);return
				ids[id]=true
	var cell:Vector2i=city._sector_nodes.keys()[0]
	var old:Node3D=city._sector_nodes[cell]
	city._sector_nodes.erase(cell);old.free()
	city._load_sector(cell)
	var after:=signature(city)
	if before!=after or before.size()!=303 or bodies!=303 or occluders!=303:
		push_error("Reload or geometry count mismatch");quit(1);return
	var keys:Array=before.keys();keys.sort()
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	for key in keys:h.update((str(key)+before[key]).to_utf8_buffer())
	var digest:=h.finish().hex_encode()
	if digest!="fd29c1190b7a0e5d3e2326a62103d62d7e5f95e76d9886c21add56b0ae479b72":
		push_error("Fixed original visual/collision witness changed "+digest);quit(1);return
	if city._city_mesh_bundles.size()!=36 or city._city_mesh_bundle_hits!=268 \
			or city._city_mesh_bundle_bytes!=10823616 or city._city_mesh_bundle_bytes>city.CITY_MESH_BUNDLE_BYTES:
		push_error("Expected bounded immutable bundle reuse");quit(1);return
	print("GSA_OTA_CITY_MESH_BUNDLE_EXACT_PASS ",before.size()," ",bodies," ",occluders," ",digest)
	print("GSA_OTA_CITY_MESH_BUNDLE_LIMIT_PASS ",city._city_mesh_bundles.size()," ",city._city_mesh_bundle_bytes," ",city._city_mesh_bundle_hits)
	RenderingServer.render_loop_enabled=true
	var retired:=city.get_instance_id();city=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(retired):push_error("City bundle scene failed to retire");quit(1);return
	quit.call_deferred()
