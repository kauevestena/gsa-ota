extends SceneTree
## Exercise the real scene's geometry, without granting a raw capture.
const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const Support := preload("res://campaign/hist_01_photo_support.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")


func _initialize() -> void:
	_run.call_deferred()


func _direct(s: RefCounted, id: String, pose: Transform3D, k: Dictionary) -> Dictionary:
	var facts: Dictionary = s.receipt(id, pose, k)
	facts["facade_visibility_profile"] = Support.FACADE_VISIBILITY_PROFILE
	facts["simulated_visible_facades"] = s.visible_facades(pose, k)
	return facts


func _exact(s: RefCounted, id: String, pose: Transform3D, k: Dictionary) -> bool:
	return var_to_bytes(s.live_capture_geometry(id, pose, k)) == var_to_bytes(_direct(s, id, pose, k))


func _run() -> void:
	change_scene_to_file("res://campaign/hist_01_recon.tscn")
	await scene_changed
	var s: RefCounted = current_scene.get("_photo_support")
	assert(s.surface_count() == 20)
	var count := 0
	for i in 64:
		var x: float = Route.local_position(Route.FRONTAGES[i % 20]).x
		var pose := Sensor.optical_pose(Vector3(x + float(i % 3) * 0.15,0,0),float(i % 4)*5,float(i % 5)*3)
		var k := Sensor.optics()
		for rep in 4:
			if not _exact(s, "capture-%d-%d" % [i,rep], pose, k):
				push_error("Stationary retake or changed pose was not exact")
				quit(1)
				return
			count += 1
	var pose := Sensor.optical_pose(Vector3(20,0,0))
	var k := Sensor.optics()
	assert(_exact(s,"before",pose,k))
	assert(_exact(s,"promote",pose,k))
	var result: Dictionary = s.live_capture_geometry("mutate",pose,k)
	assert(not result.candidate_cell_ids.is_empty() and not result.simulated_visible_facades.is_empty())
	result.candidate_cell_ids.clear()
	result.projected_min_side_px.clear()
	result.simulated_visible_facades[0].id = "tampered"
	result.quality_eligible_cell_ids.append("tampered")
	assert(_exact(s,"independent",pose,k))
	k.cx += 12.0
	k.k1 = -0.14
	k.k2 = 0.035
	for i in 3: assert(_exact(s,"calibrated-%d"%i,pose,k))
	k.fx = INF
	for i in 3: assert(_exact(s,"invalid-%d"%i,pose,k))
	assert(_exact(s,"returned",pose,Sensor.optics()))
	var synthetic := Support.new()
	synthetic.add_rendered_wall("wall", AABB(Vector3(15,0,-12),Vector3(10,5,7)),0.12)
	for i in 3: assert(_exact(synthetic,"open-%d"%i,pose,Sensor.optics()))
	synthetic.add_rendered_box(AABB(Vector3(15,0,-2.9),Vector3(10,5,0.4)),"","new opaque screen")
	for i in 3: assert(_exact(synthetic,"blocked-%d"%i,pose,Sensor.optics()))
	assert(synthetic.live_capture_geometry("blocked",pose,Sensor.optics()).simulated_visible_facades.is_empty())
	synthetic.add_rendered_wall("other",AABB(Vector3(35,0,-12),Vector3(10,5,7)),0.12)
	for i in 3: assert(_exact(synthetic,"newwall-%d"%i,pose,Sensor.optics()))
	assert(current_scene.camera_observation().is_empty() and current_scene.photo_support_at(0).is_empty())
	print("GSA_OTA_HIST01_LIVE_RETAKE_GEOMETRY_PASS ",count)
	quit()
