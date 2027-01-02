extends SceneTree
const EXPECTED={
"old_center_preview":[203,"e6eae4771c405bbb223ce4f935af2ea1ba14ab12d3f3659c826044be942f9d47"],
"waterfront_preview":[314,"e4bf0b890c171370f06ca8dec71c577308330c437512cf7fb2e7d7b1591c4a61"],
"waterfront_east_preview":[383,"65e443f134a68e5abb43a4d244bb4925c8212d9c12f1f7b5d23d530ac65c8b75"],
"port_approach_preview":[323,"f55b9335b382c515b454f45520ce4649820cb77f33186727de444c11353fc8e7"]
}
func _initialize()->void:_run.call_deferred()
func fail(s:String)->void:push_error(s);quit(1)
# Canonical per-shop geometry independent of face material batching.
func signature(shop:Node3D)->String:
	var verts:=PackedVector3Array();var normals:=PackedVector3Array()
	var uvs:=PackedVector2Array();var indices:=PackedInt32Array()
	var palette:=PackedInt64Array()
	for child:MeshInstance3D in shop.get_children():
		var mat:=child.material_override as StandardMaterial3D
		if mat==null or mat.albedo_texture!=null or not is_equal_approx(mat.roughness,.94):return ""
		for i in child.mesh.get_surface_count():
			var arrays:=child.mesh.surface_get_arrays(i)
			var start:=verts.size()
			var original_count:int=arrays[Mesh.ARRAY_VERTEX].size()
			if mat.vertex_color_use_as_albedo:
				for k in original_count:
					if arrays[Mesh.ARRAY_COLOR][k].to_rgba32()==Color("#eadfbc").to_rgba32():
						original_count=k;break
			verts.append_array(arrays[Mesh.ARRAY_VERTEX].slice(0,original_count))
			normals.append_array(arrays[Mesh.ARRAY_NORMAL].slice(0,original_count))
			uvs.append_array(arrays[Mesh.ARRAY_TEX_UV].slice(0,original_count))
			for k in original_count:
				var color:Color=arrays[Mesh.ARRAY_COLOR][k] if mat.vertex_color_use_as_albedo else mat.albedo_color
				palette.append(color.to_rgba32())
			var end_seen:=false
			for index in arrays[Mesh.ARRAY_INDEX]:
				if index>=original_count:end_seen=true;continue
				if end_seen:return ""
				indices.append(start+index)
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes([shop.global_transform,verts,normals,uvs,indices,palette]))
	return h.finish().hex_encode()
func _run()->void:
	for scene in ["old_center_preview","waterfront_preview","waterfront_east_preview","port_approach_preview"]:
		change_scene_to_file("res://city/"+scene+".tscn");await scene_changed
		var city:=current_scene
		RenderingServer.render_loop_enabled=false
		for cell in city._sector_specs.keys():city._load_sector(cell)
		var values:Array[String]=[]
		var retained:Array[String]=[]
		var nodes:=0;var unique:Dictionary={}
		for holder in city._sector_nodes.values():
			for block in holder.get_children():
				var shop:=block.get_node_or_null("CornerShopFront") as Node3D
				if shop==null:continue
				var digest:=signature(shop)
				if digest.is_empty():fail("Missing palette or geometry");return
				values.append(digest)
				if int(String(block.name).split("_")[2])<7:retained.append(digest)
				for child in shop.get_children():
					if child.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not child.material_override.vertex_color_use_as_albedo or child.mesh.get_surface_count()!=1:
						fail("Incorrect merged art or shadows");return
					nodes+=1;unique[child.mesh.get_instance_id()]=true
		values.sort()
		var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
		for digest in values:h.update(digest.to_utf8_buffer())
		var digest:=h.finish().hex_encode()
		if scene=="port_approach_preview":
			retained.sort()
			var original:=HashingContext.new();original.start(HashingContext.HASH_SHA256)
			for value in retained:original.update(value.to_utf8_buffer())
			if retained.size()!=203 or original.finish().hex_encode()!=EXPECTED["old_center_preview"][1]:
				fail("Port changed retained Old Center storefronts");return
		if [values.size(),digest]!=EXPECTED[scene] or nodes!=values.size() or unique.size()!=(5 if scene=="port_approach_preview" else 3):
			fail("Merged palette geometry differs "+str([scene,values.size(),digest,nodes,unique.size()]));return
		print("GSA_OTA_CITY_SHOP_COLOR_EXACT_PASS ",scene," ",values.size()," ",digest," ",nodes," ",unique.size())
		var id:=city.get_instance_id();city=null
		RenderingServer.render_loop_enabled=true
		change_scene_to_file("res://Title.tscn");await scene_changed
		for i in 4:await process_frame
		if is_instance_id_valid(id):fail("City did not retire");return
	quit.call_deferred()
