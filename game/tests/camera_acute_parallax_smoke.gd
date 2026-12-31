extends SceneTree
## Analytical controls for the shared 5-degree gate, separate from the
## frozen Gate A adapter input and its external expected results.

const Camera := preload("res://science/camera_kernel.gd")


func _initialize() -> void:
	var controls := [
		[0.1, false], [5.0 * tan(deg_to_rad(4.9) / 2.0), false],
		[5.0 * tan(deg_to_rad(5.1) / 2.0), true], [5.0, true],
	]
	for row: Array in controls:
		var y: float = row[0]
		var result := Camera.triangulate(
			{"origin": [0, 0, 0], "direction": [5, y, 0]},
			{"origin": [10, 0, 0], "direction": [-5, y, 0]})
		if not row[1]:
			if result != {"reason": "insufficient_parallax"}:
				_fail("Nearly opposed rays falsely passed the shared 5-degree gate")
				return
		else:
			var point: Array = result.get("enu_m", [])
			if point.size() != 3 or absf(point[0] - 5.0) > 1e-6 or absf(point[1] - y) > 1e-6 \
					or absf(point[2]) > 1e-6 or absf(result.ray_separation_m) > 1e-6:
				_fail("Forward crossing failed the analytical point or separation")
				return
	print("GSA_OTA_CAMERA_ACUTE_PARALLAX_PASS 4")
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
