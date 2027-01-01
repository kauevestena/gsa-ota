extends SceneTree
func _initialize()->void:_run.call_deferred()
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	var city:=current_scene
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	var n:=0
	for child in city.get_node("CityCurbsideParking").get_children():
		var mesh:Mesh=child.mesh
		h.update(var_to_bytes([mesh.surface_get_format(0),mesh.surface_get_primitive_type(0),mesh.surface_get_arrays(0)]))
		n+=mesh.surface_get_array_len(0)
	var hash:=h.finish().hex_encode()
	print("GSA_OTA_CITY_PAINT_STORAGE_WITNESS ",n," ",hash)
	if n!=54246:push_error("Original nonindexed count changed");quit(1);return
	var id:=city.get_instance_id();city=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):push_error("Paint scene did not retire");quit(1);return
	quit.call_deferred()
