extends SceneTree
func _initialize()->void:_run.call_deferred()
func _run()->void:
	change_scene_to_file("res://city/market_east_preview.tscn");await scene_changed
	var world:=current_scene
	# Deterministically stream all Market cells once in bounded groups,
	# inspect actual canopy nodes, then clean them up. No new lot or collider.
	var count:=0
	for cell in world._sector_specs:
		if cell.x>=0:continue
		var was_loaded:bool=world._sector_nodes.has(cell)
		world._load_sector(cell)
		var holder:=world._sector_nodes[cell] as Node3D
		for block in holder.get_children():
			var canopy:=block.get_node_or_null("MarketCanopy") as MeshInstance3D
			if canopy==null:continue
			count+=1
			var shop:=block.get_node_or_null("MarketShopFront") as Node3D
			if shop==null or shop.get_child_count()!=1 or canopy.get_child_count()!=0:
				push_error("Canopy changed shop/collision structure");quit(1);return
			var box:=canopy.mesh.get_aabb()
			if box.position.y<3.0 or box.end.z>1.08 or box.position.z<.1 or canopy.mesh.get_surface_count()!=1:
				push_error("Canopy clearance or mesh changed");quit(1);return
			if canopy.position!=shop.position or canopy.rotation!=shop.rotation:
				push_error("Canopy alignment changed");quit(1);return
		if not was_loaded:
			world._sector_nodes.erase(cell)
			holder.free()
	if count<80 or world._market_awning_meshes.size()>4:
		push_error("Market awning coverage "+str(count));quit(1);return
	print("GSA_OTA_MARKET_AWNINGS_PASS ",count," ",world._market_awning_meshes.size())
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	quit.call_deferred()
