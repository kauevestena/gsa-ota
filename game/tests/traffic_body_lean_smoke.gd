extends SceneTree
## Review the moving hatchback at an existing road bend from the ordinary camera.

const HATCH_FUEL_SEAM_TRIANGLES := 16
const HATCH_FRONT_GLASS_SEAL_TRIANGLES := 6
const HATCH_FRONT_WIPER_TRIANGLES := 12
const HATCH_INTAKE_RIB_TRIANGLES := 8
const HATCH_SPRUNG_TRIANGLES := 512 + 16 + 30 + 4 + HATCH_FUEL_SEAM_TRIANGLES + HATCH_FRONT_GLASS_SEAL_TRIANGLES + HATCH_FRONT_WIPER_TRIANGLES + HATCH_INTAKE_RIB_TRIANGLES + 8 # Eight additional sprung side-moulding faces.
# The fuel seam and windshield seal belong to the sprung body, not its wheels.
# Four moving compact wheels each add two sectors of eight fixed faces.
const HATCH_FIXED_TRIANGLES := 312 + 4 * 2 * 8
const Ambient = preload("res://street/ambient_car.gd")
var _capture := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _stock := "--baseline" in OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var car: Ambient = current_scene.get_node("TrafficWest")
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	walker.global_position = Vector3(-19.25, 0.90, -17.5)
	var camera := root.get_camera_3d()
	if not _stock and not _mounts_are_distinct(car):
		return
	var previous_pos := car.global_position
	var previous_yaw := car.rotation.y
	var maximum := 0.0
	var turn_time := 0
	var settle_time := 0
	var observed := 0
	var logged := false
	for time in 380:
		await physics_frame
		var lateral := angle_difference(previous_yaw, car.rotation.y) * previous_pos.distance_to(car.global_position) * 3600.0
		previous_yaw = car.rotation.y
		previous_pos = car.global_position
		var lean: float = car.get("_chassis_lean") if not _stock else 0.0
		maximum = maxf(maximum, absf(lean))
		if absf(lateral) > 0.85 and lean * lateral < 0.0 and absf(lean) > 0.016:
			turn_time += 1
		if absf(lateral) < 0.01 and absf(lean) < 0.002:
			settle_time += 1
		if not _visible_side(car, camera, time):
			continue
		observed += 1
		if time == 273:
			logged = true
			print("Traffic lean camera: car=%s camera=%s" % [car.global_transform, camera.global_transform])
			if not _capture.is_empty():
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				if img == null or img.is_empty() or img.save_png(_capture.path_join("traffic-hatchback-bend.png")) != OK:
					_fail("Could not capture the real walking camera")
					return
	print("Traffic lean: %.3f rad, %d outward-roll frames, %d settled frames, %d visible." %
		[maximum, turn_time, settle_time, observed])
	if observed < 8 or not logged or (not _stock and (maximum < 0.020 or maximum > 0.0281 or turn_time < 20 or settle_time < 30)):
		_fail("Hatchback roll did not follow the visible corner and settle on the straight")
		return
	print("GSA_OTA_TRAFFIC_CHASSIS_LEAN_PASS")
	quit()


func _visible_side(car: Ambient, camera: Camera3D, time: int) -> bool:
	if time < 135 or time > 310 or camera != root.get_camera_3d() or camera.is_position_behind(car.global_position):
		return false
	var hull := camera.unproject_position(car.global_position)
	var view := root.get_visible_rect().size
	if hull.x < view.x * 0.1 or hull.x > view.x * 0.9 or hull.y < view.y * 0.1 or hull.y > view.y * 0.9:
		return false
	var w0 := camera.unproject_position(car.to_global(Vector3(0, 0.0, -1.4)))
	var w1 := camera.unproject_position(car.to_global(Vector3(0, 0.0, 1.4)))
	return w0.distance_to(w1) > view.x * 0.055


func _mounts_are_distinct(car: Ambient) -> bool:
	var render := car.get_node("TrafficHatchback") as MeshInstance3D
	var arrays := render.mesh.surface_get_arrays(0)
	var xy := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var raw_flex: Variant = arrays[Mesh.ARRAY_TEX_UV2]
	if not raw_flex is PackedVector2Array:
		_fail("Sprung panel classification missing from the existing batch")
		return false
	var flex := raw_flex as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	if flex.size() != xy.size():
		_fail("Sprung panel classification missing from the existing batch")
		return false
	var shell := 0
	var fixed := 0
	for i in range(0, indices.size(), 3):
		var sprung := flex[indices[i]].x > 0.5
		for corner in 3:
			if (flex[indices[i + corner]].x > 0.5) != sprung:
				_fail("The roll attribute crossed from fender onto a wheel triangle")
				return false
		shell += int(sprung)
		fixed += int(not sprung)
	if shell != HATCH_SPRUNG_TRIANGLES or fixed != HATCH_FIXED_TRIANGLES:
		_fail("Roll must keep the same shaft and rim batch")
		return false
	print("Traffic chassis: %d sprung and %d fixed wheel triangles." % [shell, fixed])
	return true


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
