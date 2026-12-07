extends SceneTree
## The production route, lighting, and walking camera from two fixed player
## starting marks. The traffic is not staged or repositioned.

const WALKER_MARKS := [Vector3(-17.8, 0.90, -1.0), Vector3(17.8, 0.90, 22.0)]
const TRAFFIC_NAMES := ["TrafficWest", "TrafficEast"]
const BODY_NAMES := ["TrafficHatchback", "TrafficSedan"]
const STOCK_TRIANGLES := 720
const CAR_COLLIDER := Vector3(1.73, 1.24, 3.82)
const WALK_FRAMES := 20

var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _stock_control := "--baseline" in OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _output.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Traffic art screenshot requires an actual renderer")
		return
	for side in 2:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		current_scene.get_node("Center/Content/Street").pressed.emit()
		await scene_changed
		var car := current_scene.get_node(TRAFFIC_NAMES[side]) as CharacterBody3D
		if not _stock_control and not _verify_art(car, side):
			return
		var walker := current_scene.get_node("Walker") as CharacterBody3D
		walker.global_position = WALKER_MARKS[side]
		for frame in WALK_FRAMES:
			await physics_frame
		if not _verify_camera_view(car):
			return
		print("Traffic camera %s: (%s) at yaw %.4f" %
			[car.name, car.global_position, car.rotation.y])
		if not _output.is_empty():
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			var filename := "traffic-%s.png" % ["hatchback", "sedan"][side]
			if shot == null or shot.is_empty() or shot.save_png(_output.path_join(filename)) != OK:
				_fail("Could not save ordinary traffic camera view")
				return
	print("GSA_OTA_TRAFFIC_ART_PASS")
	quit()


func _verify_art(car: CharacterBody3D, side: int) -> bool:
	var collider := car.find_children("*", "CollisionShape3D", false, false)
	if collider.size() != 1:
		return _fail("Traffic art changed the number of physics colliders")
	var bounds := (collider[0].shape as BoxShape3D).size
	if not bounds.is_equal_approx(CAR_COLLIDER) or not collider[0].transform.is_equal_approx(Transform3D.IDENTITY):
		return _fail("Traffic art moved or resized the route collider")
	var body := car.get_node_or_null(BODY_NAMES[side]) as MeshInstance3D
	if body == null or body.mesh.get_surface_count() != 1 or 			car.find_children("*", "MeshInstance3D", true, false).size() != 1:
		return _fail("Use only one batched surface for each traffic silhouette")
	var vertices := body.mesh.get_faces()
	if vertices.size() / 3 > STOCK_TRIANGLES:
		return _fail("Traffic art exceeded the stock triangle budget")
	var bbox := body.mesh.get_aabb()
	if bbox.position.y < -0.672 or bbox.position.y > -0.668 or 			bbox.end.y > 0.78 or bbox.size.x > 1.92 or bbox.size.z > 3.97:
		return _fail("Traffic art penetrates the road or exceeds the original envelope")
	var rear_roof_edge := -INF
	for v in vertices:
		if v.y > 0.57:
			rear_roof_edge = maxf(rear_roof_edge, v.z)
	if (side == 0 and rear_roof_edge < 1.25) or (side == 1 and rear_roof_edge > 0.96):
		return _fail("Hatchback and notchback roofs no longer differ in side silhouette")
	print("%s: %d triangles, one surface; upper rear profile reaches %.3f m." %
		[body.name, vertices.size() / 3, rear_roof_edge])
	return true


func _verify_camera_view(car: CharacterBody3D) -> bool:
	var camera := root.get_camera_3d()
	if camera != current_scene.get_node("Camera"):
		return _fail("Traffic art capture replaced the live street camera")
	var screen := root.get_visible_rect()
	var low := Vector2.INF
	var high := -Vector2.INF
	for x in [-0.94, 0.94]:
		for y in [-0.67, 0.74]:
			for z in [-1.97, 1.97]:
				var at := car.to_global(Vector3(x, y, z))
				if camera.is_position_behind(at):
					return _fail("Traffic is behind the ordinary review camera")
				var p := camera.unproject_position(at)
				low = low.min(p)
				high = high.max(p)
	var area := Rect2(low, high - low)
	var projected_width := area.size.x / screen.size.x
	if projected_width < 0.07 or projected_width > 0.45 or not screen.grow(-6.0).encloses(area):
		return _fail("Traffic lacks a complete readable normal-camera silhouette: %s." % area)
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, car.global_position + Vector3.UP * 0.25)
	ray.exclude = [car.get_rid()]
	if not car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return _fail("Scene geometry occludes the traffic review subject")
	print("Traffic %s covers %.1f%% of the ordinary viewport width." % [car.name, projected_width * 100.0])
	return true


func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false
