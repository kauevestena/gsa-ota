extends SceneTree

const Pedestrian=preload("res://street/pedestrian.gd")
func _initialize()->void:_run.call_deferred()
func fail(message:String)->void:
	push_error(message);quit(1)
func _run()->void:
	change_scene_to_file("res://city/market_east_preview.tscn");await scene_changed
	var city:=current_scene
	var resident:=city.get_node_or_null("MarketResidents/MarketResident_11") as Pedestrian
	if resident==null or resident.endpoint_pause!=4.0 or resident.pace!=1.25:
		fail("Missing original Market visit timing");return
	var frontage:=Vector3(-728,.152,-347.75)
	var entrance:=Vector3(-728,.152,-341.0)
	if resident.waypoints!=PackedVector3Array([frontage]) or resident.finish!=entrance:
		fail("Original Market spur endpoints changed");return
	var path:=city.get_node_or_null("MarketEntranceSpur") as MeshInstance3D
	if path==null or absf(path.mesh.get_aabb().size.z-6.75)>.001:
		fail("Physical Market path missing");return
	var waits:=0
	var before:=resident.position
	var at_arrival:=false
	var left:=false
	var previous:=before
	var heading:=0.0
	for frame in 3600:
		await process_frame
		var pos:=resident.position
		if pos.distance_to(previous)>.04:
			fail("Visit teleported instead of walking");return
		var leg=resident._legs[resident._active_leg(resident._elapsed)]
		var t:float=resident._elapsed-leg.starts_at
		var dwelling:bool=leg.arrival_pause>0.0 and t>=leg.travel_time and t<leg.travel_time+leg.arrival_pause
		if dwelling:
			if pos.distance_to(entrance)>.001:fail("Visit pause at wrong location");return
			if waits==0:heading=resident.rotation.y
			elif absf(angle_difference(heading,resident.rotation.y))>.001:
				fail("Resident pivots during arrival pause");return
			waits+=1
			at_arrival=true
		elif at_arrival and pos.distance_to(entrance)>1.0:
			left=true;break
		previous=pos
	if not left or waits<239 or waits>241:
		fail("Market visit did not arrive, pause four seconds and leave: "+str(waits));return
	print("GSA_OTA_MARKET_VISIT_PASS 6.75 ",waits," 1.25")
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	quit.call_deferred()
