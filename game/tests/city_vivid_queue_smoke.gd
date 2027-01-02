extends SceneTree
const Ambient=preload("res://street/ambient_car.gd")
func _initialize()->void:_run.call_deferred()
func fail(s:String)->void:push_error(s);quit(1)
func _run()->void:
	change_scene_to_file("res://city/city_vivid_preview.tscn");await scene_changed
	var city:=current_scene
	var lead:=city.get_node("CityTraffic_00") as Ambient
	var follow:=city.get_node("CityTraffic_07") as Ambient
	var walker:=city.get_node("Walker") as CharacterBody3D
	var original:=walker.global_position
	# Controlled initial pose on the long eastbound straight, outside
	# the normal player spawn intersection. All movement after setup is
	# native physics; two additional actors remain on the same circuit.
	lead._distance=160.0;lead.position=lead._sample(lead._distance);lead._face(lead._distance)
	follow._distance=143.0;follow.position=follow._sample(follow._distance);follow._face(follow._distance)
	for i in [1,2,3,4,5,6]:
		var peer:=city.get_node("CityTraffic_%02d"%i) as Ambient
		peer._distance=233.0+float(i-1)*33.0;peer.position=peer._sample(peer._distance);peer._face(peer._distance)
	var tangent:Vector3=(lead._sample(lead._distance+1.5)-lead.position).normalized()
	walker.global_position=lead.global_position+tangent*16;walker.global_position.y=.93
	RenderingServer.render_loop_enabled=false
	var minimum:=INF;var leader_waited:=false;var follower_stopped:=false
	for i in 900:
		await physics_frame
		minimum=minf(minimum,lead.position.distance_to(follow.position))
		leader_waited=leader_waited or lead._city_waiting_for_player
		var gap:=fposmod(lead._distance-follow._distance,lead._route_length)
		if gap>=4.3 and gap<=6.5 and follow._city_speed<.1:follower_stopped=true
	if not leader_waited or not follower_stopped or minimum<4.3:
		fail("Vivid queue did not stop safely "+str([leader_waited,follower_stopped,minimum]));return
	walker.global_position=original
	var last_lead:=lead.position;var last_follow:=follow.position
	for i in 600:await physics_frame
	var advance_lead:=last_lead.distance_to(lead.position)
	var advance_follow:=last_follow.distance_to(follow.position)
	if advance_lead<10 or advance_follow<10:fail("Traffic failed to recover");return
	print("GSA_OTA_VIVID_QUEUE_PASS ",snappedf(minimum,.01)," ",snappedf(advance_lead,.1)," ",snappedf(advance_follow,.1))
	RenderingServer.render_loop_enabled=true
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	quit.call_deferred()
