extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
const Ambient=preload("res://street/ambient_car.gd")
func _initialize()->void:_run.call_deferred()
func fail(s:String)->void:push_error(s);quit(1)
func run_case(lateral:float)->Array:
	var scene:PackedScene=load("res://city/old_center_preview.tscn")
	var city:=scene.instantiate()
	city.preview_moving_traffic=true
	root.add_child(city);current_scene=city
	RenderingServer.render_loop_enabled=false
	var vehicle:=city.get_node_or_null("CityTraffic_00") as Ambient
	if vehicle==null or city.get_node_or_null("CityTraffic_01")==null:return []
	var walker:=city.get_node("Walker") as CharacterBody3D
	var tangent:Vector3=(vehicle._sample(vehicle._distance+1.5)-vehicle.position).normalized()
	var normal:=Vector3(-tangent.z,0,tangent.x)
	# Controlled test pose only, like the original in-lane vs beside-lane
	# simulator test. During the witness all traffic motion is native.
	walker.global_position=vehicle.global_position+tangent*16+normal*lateral
	walker.global_position.y=.93
	var shortest:=INF;var travelled:=0.0;var final_speed:=0.0
	var waiting:=false
	for i in 300:
		var prior:=vehicle.global_position
		await physics_frame
		var p:=vehicle.global_position
		var e:=Layout.to_enu(p)
		if not city._roads.any(func(road):return Layout.in_bounds(e[0],e[1],road.bounds)):
			fail("Traffic left an original road");return []
		shortest=minf(shortest,Vector2(p.x-walker.position.x,p.z-walker.position.z).length())
		var step:=p.distance_to(prior);travelled+=step;final_speed=step*60
		waiting=waiting or vehicle._city_waiting_for_player
	var id:=city.get_instance_id();city=null;vehicle=null;walker=null
	RenderingServer.render_loop_enabled=true
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(id):return []
	return [shortest,final_speed,travelled,waiting]
func _run()->void:
	var in_lane:=await run_case(0)
	var beside:=await run_case(5)
	if in_lane.size()!=4 or beside.size()!=4 or in_lane[0]<=2.5 or in_lane[1]>=.5 or beside[2]<=in_lane[2]+5 or not in_lane[3] or beside[3]:
		fail("Native ordinary lane yield mismatch "+str([in_lane,beside]));return
	print("GSA_OTA_CITY_MOVING_TRAFFIC_YIELD_PASS ",in_lane," ",beside)
	quit.call_deferred()
