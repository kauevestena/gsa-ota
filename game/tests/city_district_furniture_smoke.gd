extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(reason:String)->void:push_error(reason);quit(1)
func pair_check(city:Node,kind:String,expected:int,offset:float,radius:float)->bool:
	var parent:=city.get_node(kind)
	if parent.get_child_count()!=expected:return false
	for body in parent.get_children():
		var p:=Layout.to_enu(body.position)
		var e0:=500000.0+roundf((p[0]-500000.0)/120)*120
		if absf(absf(p[0]-e0)-offset)>.002:return false
		if absf(wrapf(p[1]-7400116.0+60,0,120)-60)<12:return false
		var valid_road:=false
		for road in city._roads:
			if road.axis=="north" and absf((road.bounds[0]+road.bounds[2])*.5-e0)<.01 and p[1]>=road.bounds[1] and p[1]<=road.bounds[3]:
				valid_road=true;break
		if not valid_road:return false
		var footprint:=[p[0]-radius,p[1]-(.8 if kind=="CityBenches" else radius),p[0]+radius,p[1]+(.8 if kind=="CityBenches" else radius)]
		for street in city._roads:
			if Layout.overlaps(footprint,street.bounds):return false
		for items in city._sector_specs.values():
			for item in items:
				var q:=Layout.to_enu(item.position)
				var envelope:=[q[0]-item.width*.5,q[1]-item.depth*.5,q[0]+item.width*.5,q[1]+item.depth*.5]
				if Layout.overlaps(footprint,envelope):return false
	return true
func _run()->void:
	for spec in [["res://city/old_center_preview.tscn",32,8],["res://city/waterfront_preview.tscn",56,16],["res://city/waterfront_east_preview.tscn",80,24],["res://city/waterfront_pier_preview.tscn",80,24]]:
		change_scene_to_file(spec[0]);await scene_changed
		var city:=current_scene
		if not pair_check(city,"CityStreetlamps",spec[1],7.05,.09) or not pair_check(city,"CityBenches",spec[2],11.0,.325):
			fail("District furniture clearance, count or road mismatch "+str(spec));return
		for label in ["CityLampPoles","CityLampArms","CityLampHeads"]:
			if city.get_node(label).multimesh.instance_count!=spec[1]:fail("Lamp batch count");return
		if city.get_node("CityBenchSlats").multimesh.instance_count!=spec[2]*6 or city.get_node("CityBenchSupports").multimesh.instance_count!=spec[2]*2:
			fail("Bench batch count");return
		var id:=city.get_instance_id();city=null
		change_scene_to_file("res://Title.tscn");await scene_changed
		for i in 4:await process_frame
		if is_instance_id_valid(id):fail("City did not retire");return
	print("GSA_OTA_CITY_DISTRICT_FURNITURE_PASS 32 8 56 16 80 24")
	print("GSA_OTA_CITY_PIER_FURNITURE_PASS 80 24")
	quit.call_deferred()
