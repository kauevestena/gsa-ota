extends SceneTree
func _initialize()->void:_run.call_deferred()
func _run()->void:
	change_scene_to_file("res://city/waterfront_east_preview.tscn");await scene_changed
	for i in 5:await physics_frame
	var city:=current_scene
	var counts:=[0,0,0]
	for cell in city._sector_specs:
		for item in city._sector_specs[cell]:
			var col:=int(item.name.split("_")[1])
			counts[0 if col<8 else (1 if col<12 else 2)]+=1
	var paint:=[]
	for m in city.get_node("CityCurbsideParking").get_children():paint.append(m.mesh.surface_get_array_len(0)/6)
	print("GSA_CITY_EAST_INVENTORY ",city._roads.size()," ",counts," ",city._street_fixture_count," ",city._curbside_count," ",city._closer_frontage_count," ",paint," peds ",city.get_node("CityPedestrians").get_child_count()," parks ",city.get_node("CityParkedFleet").get_child_count())
	if city._roads.size()!=24 or counts!=[303,166,107] or city._street_fixture_count!=5280 or city._curbside_count!=535 or city._closer_frontage_count!=526 or paint!=[535,535,15529] or city.get_node("CityPedestrians").get_child_count()!=20 or city.get_node("CityParkedFleet").get_child_count()!=17:
		push_error("Waterfront east inventory changed");quit(1);return
	print("GSA_OTA_WATERFRONT_EAST_INVENTORY_PASS 24 303 166 107 5280 535 526 15529 20 17")
	var id:=city.get_instance_id();city=null;change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):push_error("City did not retire");quit(1);return
	quit.call_deferred()
