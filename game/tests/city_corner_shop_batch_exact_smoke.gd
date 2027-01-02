extends SceneTree
# Exact mesh arrays, world transforms and defined material values from
# the native-reviewed per-building corner art, independent of instancing.
const EXPECTED={
	"old_center_preview":[1015,486,"432a38741c9cc5b290170e00c73d649b0a8dbc43d11d4cd58ace6599b56b043e"],
	"waterfront_preview":[1570,745,"b8d798bb9d9062ed90a11c0176eb39ea583d2e0ecef458592858995c1d5acaa4"],
	"waterfront_east_preview":[1915,908,"98034f74f46274aa6a0b48fff6dacfbcbdf244675d5f3934c082c0d48085141b"]
}
func _initialize()->void:_run.call_deferred()
func fail(message:String)->void:push_error(message);quit(1)
func mesh_digest(mesh:Mesh,material:StandardMaterial3D,where:Transform3D)->String:
	var arrays:Array=[]
	for surface in mesh.get_surface_count():arrays.append(mesh.surface_get_arrays(surface))
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes([where,material.albedo_color,material.roughness,material.uv1_scale,arrays]))
	return h.finish().hex_encode()
func signature(city:Node)->Array:
	var records:Array[String]=[]
	var unique:Dictionary={}
	var nodes:=0
	for holder in city._sector_nodes.values():
		for block in holder.get_children():
			if block.get_node_or_null("CornerShopFront")!=null:return []
			var sector:=block.get_node_or_null("CornerShopSector") as Node3D
			if sector==null:continue
			if not sector.top_level or sector.global_transform!=Transform3D.IDENTITY:return []
			for child in sector.get_children():
				if not child is MultiMeshInstance3D or child.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:return []
				var b:AABB=child.multimesh.mesh.get_aabb()
				if b.position.z<-.02 or b.end.z>.25 or b.position.y<0 or b.end.y>3.1:return []
				unique[child.multimesh.mesh.get_instance_id()]=true
				var poses:Array=child.get_meta("logical_shop_transforms",[])
				if DisplayServer.get_name()=="headless" and poses.size()!=child.multimesh.instance_count:return []
				for index in child.multimesh.instance_count:
					var pose:Transform3D=poses[index] if DisplayServer.get_name()=="headless" else child.multimesh.get_instance_transform(index)
					records.append(mesh_digest(child.multimesh.mesh,child.material_override,child.global_transform*pose))
				nodes+=1
	records.sort()
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	for record in records:h.update(record.to_utf8_buffer())
	return [records.size(),nodes,h.finish().hex_encode(),unique.size()]
func _run()->void:
	for spec in EXPECTED:
		change_scene_to_file("res://city/"+spec+".tscn");await scene_changed
		var city:=current_scene
		RenderingServer.render_loop_enabled=false
		for cell in city._sector_specs.keys():city._load_sector(cell)
		var found:=signature(city)
		if found!=EXPECTED[spec]+[5]:
			fail("Corner art geometry, draw batches or mesh resources differ "+str([spec,found]));return
		var cell:Vector2i=city._sector_nodes.keys()[0]
		var old:Node3D=city._sector_nodes[cell]
		city._sector_nodes.erase(cell);old.free()
		city._load_sector(cell)
		if signature(city)!=found:
			fail("Corner art did not survive stream-out/reload exactly");return
		print("GSA_OTA_CITY_SHOP_BATCH_EXACT_PASS ",spec," ",found[0]," ",found[1]," ",found[2])
		var id:=city.get_instance_id();city=null
		RenderingServer.render_loop_enabled=true
		change_scene_to_file("res://Title.tscn");await scene_changed
		for i in 4:await process_frame
		if is_instance_id_valid(id):fail("City failed to retire");return
	quit.call_deferred()
