extends SceneTree
# Preview art is deliberately separate from immutable building geometry.
func _initialize()->void:_run.call_deferred()
func fail(message:String)->void:push_error(message);quit(1)
func _run()->void:
	var counts:Array=[]
	for spec in ["old_center_preview","waterfront_preview","waterfront_east_preview"]:
		change_scene_to_file("res://city/"+spec+".tscn");await scene_changed
		var city:=current_scene
		RenderingServer.render_loop_enabled=false
		for cell in city._sector_specs.keys():city._load_sector(cell)
		var count:=0
		var unique:Dictionary={}
		for holder in city._sector_nodes.values():
			for block in holder.get_children():
				var parts:=String(block.name).split("_")
				var bay:=int(parts[4])
				var shop:=block.get_node_or_null("CornerShopFront") as Node3D
				if bay==1:
					if shop!=null:fail("Interior bay has outside corner shop");return
					continue
				if shop==null or shop.get_child_count()<3:fail("Missing shop");return
				count+=1
				var body:=block.get_child(0) as StaticBody3D
				var collision:=body.get_child(0) as CollisionShape3D
				var width:float=collision.shape.size.x
				var world_normal:Vector3=block.global_basis*shop.basis.z
				if absf(absf(shop.position.x)-width*.5)>.001 or absf(world_normal.x-(-1.0 if bay==0 else 1.0))>.001:
					fail("Shop faces wrong street flank");return
				for child in shop.get_children():
					if not child is MeshInstance3D or child.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
						fail("Shop added collision or shadows");return
					var bounds:AABB=child.mesh.get_aabb()
					if bounds.position.z<-.02 or bounds.end.z>.25 or bounds.position.y<0 or bounds.end.y>3.1:
						fail("Shop exceeds shallow frontage envelope "+str(bounds));return
					unique[child.mesh.get_instance_id()]=true
		if count==0 or city._corner_shop_meshes.size()!=3 or unique.size()>18:
			fail("Missing art or unbounded shop cache "+str([count,unique.size()]));return
		counts.append([count,unique.size()])
		var id:=city.get_instance_id();city=null
		RenderingServer.render_loop_enabled=true
		change_scene_to_file("res://Title.tscn");await scene_changed
		for i in 4:await process_frame
		if is_instance_id_valid(id):fail("Shop city failed to retire");return
	print("GSA_OTA_CITY_CORNER_SHOP_PASS ",counts)
	quit.call_deferred()
