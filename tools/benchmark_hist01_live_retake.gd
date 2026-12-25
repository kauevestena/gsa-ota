extends SceneTree
## Run: godot --headless --fixed-fps 60 --path game --script tools/benchmark_hist01_live_retake.gd
## CPU-only real Recon geometry benchmark, not shutter/render latency or FPS.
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


func _sample(s: RefCounted, poses: Array[Transform3D], k: Dictionary, mode: String, cached: bool) -> Array:
	s._clear_live_retake()
	var total := 0
	var start := Time.get_ticks_usec()
	for batch in 8:
		for i in 64:
			var n := 0 if mode == "stationary" else (i if mode == "distinct" else floori(i / 4.0))
			var id := "photo-%d" % i
			var result: Dictionary = s.live_capture_geometry(id, poses[n], k) if cached else _direct(s,id,poses[n],k)
			total += result.candidate_cell_ids.size() + result.simulated_visible_facades.size()
	return [Time.get_ticks_usec() - start,total]


func _median(values: Array[float]) -> float:
	values.sort()
	var n := values.size()
	return (values[n / 2 - 1] + values[n / 2]) * 0.5


func _run() -> void:
	change_scene_to_file("res://campaign/hist_01_recon.tscn")
	await scene_changed
	var s: RefCounted = current_scene.get("_photo_support")
	assert(s.surface_count() == 20)
	var poses: Array[Transform3D] = []
	var k := Sensor.optics()
	for i in 64:
		var x:float = Route.local_position(Route.FRONTAGES[i%20]).x
		var pose := Sensor.optical_pose(Vector3(x+float(i%3)*0.15,0,0),float(i%4)*5,float(i%5)*3)
		poses.append(pose)
		# Warm the same spatial buckets and verify every independent retake.
		for rep in 4:
			var id := "witness-%d-%d" % [i,rep]
			assert(var_to_bytes(s.live_capture_geometry(id,pose,k)) == var_to_bytes(_direct(s,id,pose,k)))
	for mode in ["stationary","distinct","blocks4"]:
		_sample(s,poses,k,mode,false)
		_sample(s,poses,k,mode,true)
		var direct: Array[float] = []
		var cached: Array[float] = []
		var deltas: Array[float] = []
		var wins := 0
		for i in 8:
			var a: Array
			var b: Array
			if i%2 == 0:
				a = _sample(s,poses,k,mode,false)
				b = _sample(s,poses,k,mode,true)
			else:
				b = _sample(s,poses,k,mode,true)
				a = _sample(s,poses,k,mode,false)
			assert(a[1] == b[1])
			direct.append(a[0])
			cached.append(b[0])
			deltas.append(b[0]-a[0])
			wins += int(b[0] < a[0])
			print("LIVE_RETAKE_PAIR ",mode," ",i," ",a[0]," ",b[0]," ",a[1])
		print("LIVE_RETAKE_MEDIAN_US_512 ",mode," ",_median(direct)," ",_median(cached)," ",_median(deltas)," ",wins)
	assert(current_scene.camera_observation().is_empty() and current_scene.photo_support_at(0).is_empty())
	print("GSA_OTA_HIST01_LIVE_RETAKE_BENCH_PASS")
	quit()
