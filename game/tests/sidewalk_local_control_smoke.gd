extends SceneTree
const Fit = preload("res://science/sidewalk_local_control.gd")
const Camera = preload("res://science/camera_kernel.gd")
const K := {"width":640,"height":480,"fx":440.0,"fy":440.0,"cx":320.0,"cy":240.0,"k1":-0.026}
# Right east, down negative up, forward north. Camera axes are right-handed.
const AXES := [[1.0,0.0,0.0],[0.0,0.0,-1.0],[0.0,1.0,0.0]]

func _initialize() -> void:
	var file := FileAccess.open("res://tests/fixtures/sidewalk_runtime_segments.json", FileAccess.READ)
	if file == null:
		push_error("Pinned sidewalk fixture unavailable")
		quit(1)
		return
	var data: Dictionary = JSON.parse_string(file.get_as_text())
	for row: Dictionary in data.segments:
		var east: float = row.center_enu_m[0]
		var exact := [east - 1.5, 7400302.5, 101.4]
		var biased := [exact[0]+.35,exact[1]-.43,exact[2]+.28]
		var controls: Dictionary = row.published_controls_enu_m
		var views: Array = []
		for id in controls:
			var point: Array = controls[id]
			var uv := Camera.project(K,[point[0]-exact[0],exact[2]-point[2],point[1]-exact[1]])
			assert(uv.has("pixel"))
			views.append({"id":id,"pixel":uv.pixel})
		var solved := Fit.fit(biased,AXES,K,views,controls)
		assert(solved.get("count",0)==3, str(solved))
		for i in 3: assert(absf(solved.origin[i]-exact[i]) < 0.000001)
		assert(Fit.fit(biased,AXES,K,[views[0],views[1],views[0]],controls).reason == "need_controls")
		var contaminated := views.duplicate()
		contaminated.append({"id":"curb","pixel":[0,0]})
		assert(Fit.fit(biased,AXES,K,contaminated,controls).origin == solved.origin)
		var false_pose := biased.duplicate()
		false_pose[0] += 10.0
		assert(Fit.fit(false_pose,AXES,K,views,controls).reason == "correction_limit")
		var weak: Array = views.duplicate(true)
		weak[1].pixel = weak[0].pixel
		weak[2].pixel = weak[0].pixel
		assert(Fit.fit(biased, AXES, K, weak, controls).reason == "weak_geometry")
		var wrong: Array = views.duplicate(true)
		wrong[1].pixel[1] += 12.0
		assert(Fit.fit(biased, AXES, K, wrong, controls).reason == "reprojection")
		assert(Fit.fit(biased, [AXES[1], AXES[0], AXES[2]], K, views, controls).reason == "invalid_pose")
	print("GSA_OTA_SIDEWALK_LOCAL_CONTROL_PASS 8")
	quit()
