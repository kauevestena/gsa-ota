extends SceneTree
const Support:=preload("res://campaign/hist_01_photo_support.gd")
const Sensor:=preload("res://campaign/hist_01_raw_image.gd")
func _initialize()->void:_run.call_deferred()
func fail(s:String)->void:push_error(s);quit(1)
func _run()->void:
	var pose:=Sensor.optical_pose(Vector3(20,0,0))
	var k:=Sensor.optics()
	var s:=Support.new()
	s.add_rendered_wall("wall",AABB(Vector3(15,0,-12),Vector3(10,5,7)),.12)
	# Warm both the exact retake and static view bands.
	var before:=s.live_capture_geometry("first",pose,k)
	var warm:=s.live_capture_geometry("warm",pose,k)
	if before.candidate_cell_ids.is_empty() or before.simulated_visible_facades.is_empty() or s._retake_facts.is_empty():
		fail("Clear cache was not actually warm");return
	var saved:=var_to_bytes(warm)
	var bands:=s._bands.duplicate(true)
	var blocked:Array[Dictionary]=[{"id":"moving car","bounds":AABB(Vector3(15,0,-2.9),Vector3(10,5,.4))}]
	if not s.set_dynamic_blockers(blocked):fail("Blocking snapshot failed");return
	var dirty:=s.live_capture_geometry("blocked",pose,k)
	if not dirty.candidate_cell_ids.is_empty() or not dirty.simulated_visible_facades.is_empty():
		fail("Moving blocker left a stale clear receipt");return
	var dirty_saved:=var_to_bytes(dirty)
	# Repeated exact dirty input may be cached, then a changed render
	# snapshot clears only the retake witness, not static view bands.
	if s.live_capture_geometry("blocked-again",pose,k).candidate_cell_ids.size()!=0:fail("Dirty retake");return
	blocked[0].bounds=AABB(Vector3(35,0,-2.9),Vector3(10,5,.4))
	if not s.set_dynamic_blockers(blocked):fail("Moved snapshot");return
	var clear:=s.live_capture_geometry("clear",pose,k)
	if clear.candidate_cell_ids!=before.candidate_cell_ids or clear.simulated_visible_facades!=before.simulated_visible_facades:
		fail("Moved blocker did not reveal support");return
	if var_to_bytes(warm)!=saved or var_to_bytes(dirty)!=dirty_saved or s._bands!=bands:
		fail("Old receipt or static broadphase changed");return
	if s.set_dynamic_blockers([{"id":"invalid","bounds":AABB(Vector3.ZERO,Vector3(-1,1,1))}]):
		fail("Invalid dynamic geometry was accepted");return
	if not s.set_dynamic_blockers([]) or s.live_capture_geometry("empty",pose,k).candidate_cell_ids!=before.candidate_cell_ids:
		fail("Empty dynamic snapshot");return
	print("GSA_OTA_HIST01_DYNAMIC_BLOCKER_RETAKE_PASS ",before.candidate_cell_ids.size()," 0 ",clear.candidate_cell_ids.size())
	quit()
