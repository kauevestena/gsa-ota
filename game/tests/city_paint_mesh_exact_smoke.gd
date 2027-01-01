extends SceneTree
func _initialize()->void:_run.call_deferred()
func _check(scene:String)->Array:
	change_scene_to_file(scene);await scene_changed
	var city:=current_scene
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	var n:=0
	for child in city.get_node("CityCurbsideParking").get_children():
		var mesh:Mesh=child.mesh
		h.update(var_to_bytes([mesh.surface_get_format(0),mesh.surface_get_primitive_type(0),mesh.surface_get_arrays(0)]))
		n+=mesh.surface_get_array_len(0)
	var hash:=h.finish().hex_encode()

	var id:=city.get_instance_id();city=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):push_error("Paint scene did not retire");quit(1);return []
	return [n,hash]

func _run()->void:
	var old:Array=await _check("res://city/old_center_preview.tscn")
	var west:Array=await _check("res://city/waterfront_preview.tscn")
	var east:Array=await _check("res://city/waterfront_east_preview.tscn")
	if old.size()!=2 or west.size()!=2 or east.size()!=2:quit(1);return
	print("GSA_OTA_CITY_PAINT_STORAGE_WITNESS ",old[0]," ",old[1])
	print("GSA_OTA_CITY_WATERFRONT_PAINT_STORAGE_WITNESS ",west[0]," ",west[1])
	print("GSA_OTA_CITY_EAST_PAINT_STORAGE_WITNESS ",east[0]," ",east[1])
	if old[0]!=54246 or old[1]!="f4d5bd6be8088b4e81c72204d45418fdf57bb6a1fb3741bb8067ed76ce40d304":push_error("Original nonindexed storage changed");quit(1);return
	if west[0]!=80406 or west[1]!="fd4be17f26d588d8207dd5a4230e61b5061726a51b1b2eb68653e25b62080084":push_error("Waterfront nonindexed storage changed");quit(1);return
	if east[0]!=99594 or east[1]!="c20fa9af2f969baaa949b224f209873060cb7585997259c63257201d92be11e9":push_error("Eastern Waterfront nonindexed storage changed");quit(1);return
	quit.call_deferred()
