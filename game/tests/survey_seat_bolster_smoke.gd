extends "res://tests/survey_door_art_smoke.gd"
## Ordinary E boarding, then a test-only close passenger-seat review.
var _left: MeshInstance3D
var _right: MeshInstance3D
var _original: ArrayMesh
var _molded: ArrayMesh


func _verify_skin(index: int) -> bool:
	if not super._verify_skin(index):
		return false
	_left = _car.get_node("LeftClothSeatback") as MeshInstance3D
	_right = _car.get_node("RightClothSeatback") as MeshInstance3D
	_molded = _left.mesh as ArrayMesh
	_original = _car._author_front_seat(false)
	if _molded != _right.mesh or _molded.get_surface_count() != 1 or _original.get_surface_count() != 1:
		return _fail("Both seats must share exactly one cloth mesh surface")
	if _original.get_faces().size() != 504 or _molded.get_faces().size() != 540 or \
			not _original.get_aabb().is_equal_approx(_molded.get_aabb()):
		return _fail("Only twelve bounded front panel triangles may be added")
	var old_points: PackedVector3Array = _original.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var points: PackedVector3Array = _molded.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in old_points:
		if not points.has(v):
			return _fail("A retained seat or headrest ring vertex moved")
	print("GSA_OTA_SURVEY_SEAT_BOLSTER_SCOPE_PASS %d" % index)
	return true


func _board(index: int) -> bool:
	if not await super._board(index):
		return false
	if index != 1:
		_left = null
		_right = null
		_original = null
		_molded = null
		return true
	var camera := Camera3D.new()
	camera.name = "SeatbackReviewCamera"
	camera.fov = 62
	camera.near = 0.04
	_car.add_child(camera)
	camera.position = Vector3(0.32, 0.45, -0.35)
	camera.look_at(_car.to_global(Vector3(0.32, 0.26, 0.52)), Vector3.UP)
	camera.make_current()
	var a := camera.unproject_position(_car.to_global(Vector3(0.11, 0.012, 0.48)))
	var b := camera.unproject_position(_car.to_global(Vector3(0.53, 0.48, 0.48)))
	if not root.get_visible_rect().grow(-4).has_point(a) or not root.get_visible_rect().grow(-4).has_point(b):
		return _fail("The test camera did not frame the passenger seat")
	if not _output.is_empty():
		var bounds := Rect2(a, Vector2.ZERO)
		for seat in [_left, _right]:
			var box := _original.get_aabb()
			for x in [box.position.x, box.end.x]:
				for y in [box.position.y, box.end.y]:
					for z in [box.position.z, box.end.z]:
						bounds = bounds.expand(camera.unproject_position(seat.to_global(Vector3(x, y, z))))
		bounds = bounds.grow(6)
		var before: Image
		paused = true
		for phase in ["before", "after"]:
			_left.mesh = _original if phase == "before" else _molded
			_right.mesh = _left.mesh
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			if shot == null or shot.save_png(_output.path_join("survey-seat-bolster-%s.png" % phase)) != OK:
				return _fail("Could not capture the seatback inspection")
			if phase == "before":
				before = shot
			else:
				var changed := 0
				for y in shot.get_height():
					for x in shot.get_width():
						if before.get_pixel(x,y) != shot.get_pixel(x,y):
							if not bounds.has_point(Vector2(x,y)):
								return _fail("Seat comparison changed pixels outside projected upholstery")
							changed += 1
				if changed < 100:
					return _fail("The molded upholstery is not visible")
				print("Seat inspection changed %d pixels" % changed)
				print("GSA_OTA_SURVEY_SEAT_BOLSTER_NATIVE_PASS")
		paused = false
	_left.mesh = _molded
	_right.mesh = _molded
	current_scene.get_node("Camera").make_current()
	camera.queue_free()
	_left = null
	_right = null
	_original = null
	_molded = null
	print("GSA_OTA_SURVEY_SEAT_BOLSTER_FRAMING_PASS")
	return true
