extends "res://tests/survey_door_art_smoke.gd"
## Ordinary E boarding, then a test-only headrest inspection.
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
	_original = _car._author_front_seat(true, false)
	if _molded != _right.mesh or _molded.get_surface_count() != 1 or _original.get_surface_count() != 1:
		return _fail("Both seats must share exactly one cloth mesh surface")
	if _original.get_faces().size() != 396 or _molded.get_faces().size() != 540 or \
			not _original.get_aabb().is_equal_approx(_molded.get_aabb()):
		return _fail("Only 48 headrest triangles may be added")
	if _original.get_faces().slice(0,264) != _molded.get_faces().slice(0,264):
		return _fail("The original lower seat and both support rails must stay identical")
	var old_points: PackedVector3Array = _original.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var points: PackedVector3Array = _molded.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in old_points:
		if v.y <= 0.402 and not points.has(v):
			return _fail("A retained lower seatback vertex moved")
	var arrays := _molded.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var shared := {}
	for i in points.size():
		if points[i].y < 0.43699 or points[i].y > 0.48201:
			continue
		var normal := normals[i]
		var radial := Vector3(points[i].x,0.0,points[i].z-0.530).normalized()
		if not normal.is_finite() or absf(normal.length()-1.0) > 0.0001 or normal.dot(radial)<0.35:
			return _fail("Headrest side normal is not finite and unit length")
		if shared.has(points[i]) and shared[points[i]] != normal:
			return _fail("A padded side seam acquired a discontinuous normal")
		shared[points[i]] = normal
	if shared.size() != 24:
		return _fail("Expected two twelve-sided smooth upholstery bands")
	print("GSA_OTA_SURVEY_HEADREST_PAD_SCOPE_PASS %d" % index)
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
	var a := camera.unproject_position(_right.to_global(Vector3(-0.12,0.414,0.465)))
	var b := camera.unproject_position(_right.to_global(Vector3(0.12,0.505,0.465)))
	if not root.get_visible_rect().grow(-4).has_point(a) or not root.get_visible_rect().grow(-4).has_point(b):
		return _fail("The test camera did not frame the passenger seat")
	if not _output.is_empty():
		var bounds := Rect2(camera.unproject_position(_right.to_global(Vector3(0.0,0.45,0.53))), Vector2.ZERO)
		for seat in [_left, _right]:
			var box := AABB(Vector3(-0.12,0.414,0.465),Vector3(0.24,0.091,0.13))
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
			if shot == null or shot.save_png(_output.path_join("survey-headrest-pad-%s.png" % phase)) != OK:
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
				print("Headrest inspection changed %d pixels" % changed)
				print("GSA_OTA_SURVEY_HEADREST_PAD_NATIVE_PASS")
		paused = false
	_left.mesh = _molded
	_right.mesh = _molded
	current_scene.get_node("Camera").make_current()
	camera.queue_free()
	_left = null
	_right = null
	_original = null
	_molded = null
	print("GSA_OTA_SURVEY_HEADREST_PAD_FRAMING_PASS")
	return true
