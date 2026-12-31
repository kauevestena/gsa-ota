extends SceneTree
## Conservative broad-phase results must exactly match the original full scan.

const Probe = preload("res://street/face_skin_probe.gd")
const Ear = preload("res://street/street_ear.gd")
const Face = preload("res://street/street_face.gd")
const Human = preload("res://street/street_human.gd")

var _samples := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var overlap := PackedVector3Array([
		# Two overlapping depths and a triangle wholly behind the face plane.
		Vector3(-0.04, -0.016, -0.07), Vector3(0.04, -0.016, -0.07), Vector3(0, 0.016, -0.07),
		Vector3(-0.04, -0.016, -0.12), Vector3(0.04, -0.016, -0.12), Vector3(0, 0.016, -0.12),
		Vector3(-0.05, -0.024, 0.03), Vector3(0.05, -0.024, 0.03), Vector3(0, 0.025, 0.03),
		# Degenerate input still uses the same ray test.
		Vector3(0.01, -0.008, -0.20), Vector3(0.01, 0, -0.20), Vector3(0.01, 0.008, -0.20),
	])
	var probe := Probe.new(overlap)
	for index in range(-4, 5):
		for dx in [-0.11, -0.02, 0.0, 0.01, 0.02, 0.11]:
			for shift in [-0.000001, 0.0, 0.000001]:
				var point := Vector3(dx, index * Probe.BAND_SIZE + shift, 0.5)
				if not _check(probe, overlap, point):
					return
	var no_triangles := PackedVector3Array()
	if not _check(Probe.new(no_triangles), no_triangles, Vector3.ZERO):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 245267
	for face in 6:
		var triangles := Face.mesh(0.92 + 0.045 * face, 0.88 + 0.04 * face, face, Color.WHITE).get_faces()
		probe = Probe.new(triangles)
		for query in 160:
			var point := Vector3(rng.randf_range(-0.125, 0.125), rng.randf_range(-0.085, 0.17), 0.0)
			if not _check(probe, triangles, point):
				return
	if not _check_lazy_column_strategy():
		return
	if not _check_reused_index():
		push_error("Reused face index changed bands, columns, or eviction")
		quit(1)
		return
	if not _check_face_shell_cache():
		push_error("Face shell cache changed the exact geometry, palette, mesh ownership or eviction")
		quit(1)
		return
	if not _check_headwear_cache():
		push_error("Cached cap or hair shell changed art, fresh resource ownership or its size bound")
		quit(1)
		return
	if not _check_ear_surface_cache():
		push_error("Cached ear pair changed its geometry, complexion or mesh ownership")
		quit(1)
		return
	if not _check_fitted_stroke_cache():
		push_error("Cached brow or blink surfaces changed geometry, ownership or eviction")
		quit(1)
		return
	if not _check_neck_surface_cache():
		push_error("Reused neck and collar changed the bind surfaces or their rig ownership")
		quit(1)
		return
	if not _check_stubble_patch():
		push_error("The narrow mouth probe changed the fitted stubble")
		quit(1)
		return
	print("GSA_OTA_DOCK_STUBBLE_PATCH_EXACT")
	print("Face ray broad phase: %d exactly matching queries." % _samples)
	print("GSA_OTA_FACE_SKIN_PROBE_PASS")
	quit()


func _check(probe: Probe, triangles: PackedVector3Array, point: Vector3) -> bool:
	_samples += 1
	var offset := 0.00145
	var expected := _full_scan(point, triangles, offset)
	var actual := probe.sample(point, offset)
	if actual == expected:
		return true
	push_error("Face ray for %s returned %s (expected %s)" % [point, actual, expected])
	quit(1)
	return false


func _check_lazy_column_strategy() -> bool:
	# Build one height band with spatially separated triangles. The last
	# triangle straddles the origin and belongs to both neighboring columns.
	var triangles := PackedVector3Array()
	for col in range(-8, 8):
		var x := (float(col) + 0.5) / 64.0
		for depth: float in [-0.0625, -0.09375, -0.125]:
			triangles.append(Vector3(x - 1.0 / 256.0, 1.0 / 1024.0, depth))
			triangles.append(Vector3(x + 1.0 / 256.0, 1.0 / 1024.0, depth))
			triangles.append(Vector3(x, 5.0 / 1024.0, depth))
	triangles.append(Vector3(-1.0 / 512.0, 1.0 / 1024.0, -0.15625))
	triangles.append(Vector3(1.0 / 512.0, 1.0 / 1024.0, -0.15625))
	triangles.append(Vector3(0, 5.0 / 1024.0, -0.15625))

	var probe := Probe.new(triangles)
	var expected: Dictionary[Vector2i, PackedInt32Array] = {}
	if probe.get("_columns") != expected:
		push_error("The face probe must start with no materialized columns")
		quit(1)
		return false
	# Out-of-head rays keep exact results without creating new columns.
	for x: float in [-1.25, 1.25]:
		if not _check_strategy_sample(probe, triangles, x, expected):
			return false
	# Distinct ray positions in the same column must reuse a narrow,
	# ordered membership list rather than populating the rest of the band.
	for col: int in [-3, 3]:
		expected[Vector2i(col, 0)] = PackedInt32Array([15, 16, 17] if col == -3 else [33, 34, 35])
		var center := (float(col) + 0.5) / 64.0
		for shift in range(-3, 5):
			if not _check_strategy_sample(probe, triangles, center + shift / 4096.0, expected, -0.1):
				return false
	expected[Vector2i(-1, 0)] = PackedInt32Array([21, 22, 23, 48])
	if not _check_strategy_sample(probe, triangles, -1.0 / 4096.0, expected, -0.14):
		return false
	expected[Vector2i(0, 0)] = PackedInt32Array([24, 25, 26, 48])
	for x: float in [0.0, 1.0 / 4096.0]:
		if not _check_strategy_sample(probe, triangles, x, expected, -0.14):
			return false
	for x: float in [-1.25, 1.25]:
		if not _check_strategy_sample(probe, triangles, x, expected):
			return false
	return true


func _check_strategy_sample(probe: Probe, triangles: PackedVector3Array, x: float,
		expected: Dictionary[Vector2i, PackedInt32Array], max_hit_z := 0.0) -> bool:
	var point := Vector3(x, 3.0 / 1024.0, 0)
	var offset := 0.00145
	var reference := _full_scan(point, triangles, offset)
	if max_hit_z < 0.0 and reference.z >= max_hit_z:
		push_error("The strategy fixture must exercise an intersecting face ray at x=%s" % x)
		quit(1)
		return false
	if probe.sample(point, offset) != reference:
		push_error("Face probe strategy sample at x=%s must match the full scan" % x)
		quit(1)
		return false
	if probe.get("_columns") != expected:
		push_error("Face probe strategy at x=%s did not keep only the expected ordered columns" % x)
		quit(1)
		return false
	return true


func _full_scan(point: Vector3, triangles: PackedVector3Array, offset: float) -> Vector3:
	var nearest := 0.0
	var origin := Vector3(point.x, point.y, -0.25)
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		if point.y < minf(a.y, minf(b.y, c.y)) or point.y > maxf(a.y, maxf(b.y, c.y)):
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, Vector3.BACK, a, b, c)
		if hit != null:
			nearest = minf(nearest, hit.z)
	return Vector3(point.x, point.y, nearest - offset)

func _check_reused_index() -> bool:
	var triangles := PackedVector3Array([
		Vector3(-0.019, -0.006, -0.11), Vector3(0.018, -0.004, -0.11),
		Vector3(0.001, 0.011, -0.11)])
	var sample := Vector3(0.002, 0.003, 0.0)
	var original := Probe.new(triangles)
	var first := Probe.new(triangles, true)
	var fitted := first.sample(sample, 0.0012)
	var second := Probe.new(triangles, true)
	if first.get("_columns").is_empty() or not second.get("_columns").is_empty():
		return false
	if second.sample(sample, 0.0012) != fitted or original.sample(sample, 0.0012) != fitted:
		return false
	for index in range(1, Probe.INDEX_LIMIT + 2):
		var shifted := triangles.duplicate()
		for corner in shifted.size():
			shifted[corner] += Vector3(0.0, 0.0, index * -0.001)
		var shifted_probe := Probe.new(shifted, true)
		if shifted_probe.sample(sample, 0.0012) != _full_scan(sample, shifted, 0.0012):
			return false
	if Probe._index_cache.has(hash(triangles)) or Probe._index_cache.size() != Probe.INDEX_LIMIT:
		return false
	var after := Probe.new(triangles, true)
	return (after.get("_columns").is_empty()
		and after.get("_bands") == original.get("_bands")
		and after.get("_bounds") == original.get("_bounds")
		and after.sample(sample, 0.0012) == fitted)


func _check_face_shell_cache() -> bool:
	Face._samples.clear()
	var hue := Color("#97664e")
	var first := Face.mesh(0.95, 1.02, 3, hue)
	var repeat := Face.mesh(0.95, 1.02, 3, hue)
	var different_paint := Face.mesh(0.95, 1.02, 3, Color("#b78661"))
	var different_jaw := Face.mesh(1.07, 1.02, 3, hue)
	if (not _same_shell(first, repeat) or first == repeat
			or first.get_faces() != different_paint.get_faces()
			or first.surface_get_arrays(0)[Mesh.ARRAY_COLOR] == different_paint.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			or first.get_faces() == different_jaw.get_faces()):
		return false
	var prepared := Face.mesh_and_probe_triangles(0.95, 1.02, 3, hue)
	var first_faces: PackedVector3Array = first.get_faces()
	var changed: PackedVector3Array = prepared[1]
	if not _same_shell(first, prepared[0]) or prepared[0] in [first, repeat] or changed != first_faces:
		return false
	# Callers receive an isolated probe packet, not mutable cache state.
	changed[0] += Vector3.UP
	var cached := Face.mesh_and_probe_triangles(0.95, 1.02, 3, hue)
	if cached[0] == prepared[0] or cached[1] != first_faces or cached[1] == changed:
		return false
	for id in Face.FACE_SAMPLE_LIMIT:
		var row := Face.mesh_and_probe_triangles(0.87 + id * 0.03, 1.08, id % 6, Color.WHITE)
		if row[1] != row[0].get_faces():
			return false
	if Face._samples.size() != Face.FACE_SAMPLE_LIMIT:
		return false
	for entry in Face._samples:
		if entry.jaw == 0.95 and entry.nose == 1.02 and entry.character == 3 and entry.complexion == hue:
			return false
	var after := Face.mesh_and_probe_triangles(0.95, 1.02, 3, hue)
	return after[0] != first and _same_shell(first, after[0]) and after[1] == first_faces


func _same_shell(a: ArrayMesh, b: ArrayMesh) -> bool:
	return a.get_surface_count() == 1 and b.get_surface_count() == 1 \
		and a.get_aabb() == b.get_aabb() and a.surface_get_format(0) == b.surface_get_format(0) \
		and a.surface_get_arrays(0) == b.surface_get_arrays(0) \
		and a.get_faces() == b.get_faces() and Face.neck_rim(a) == Face.neck_rim(b)


func _check_headwear_cache() -> bool:
	Human._cap_surface_samples.clear()
	Human._hair_shell_samples.clear()
	var same := true
	for id in 6:
		var dims: Vector4 = Human.HEADS[id]
		var scalp := Face.mesh(dims.z, dims.w, id, Color.WHITE).get_faces()
		var first := _make_headwear_fixture(id, scalp)
		var repeat := _make_headwear_fixture(id, scalp)
		var left := first.find_children("*", "MeshInstance3D", true, false)
		var right := repeat.find_children("*", "MeshInstance3D", true, false)
		if left.size() != right.size() or left.size() != (3 if id == 5 else 1):
			same = false
		else:
			for i in left.size():
				var a: MeshInstance3D = left[i]
				var b: MeshInstance3D = right[i]
				var paint_a := a.material_override as StandardMaterial3D
				var paint_b := b.material_override as StandardMaterial3D
				same = (same and _same_shell(a.mesh, b.mesh) and a.mesh != b.mesh
					and a.transform == b.transform and paint_a != paint_b
					and paint_a.albedo_color == paint_b.albedo_color
					and paint_a.texture_filter == paint_b.texture_filter
					and paint_a.albedo_texture == paint_b.albedo_texture
					and paint_a.vertex_color_use_as_albedo == paint_b.vertex_color_use_as_albedo)
		first.free()
		repeat.free()
	return same and Human._cap_surface_samples.size() == 2 and Human._hair_shell_samples.size() == Human.HAIR_SHELL_LIMIT


func _make_headwear_fixture(id: int, scalp: PackedVector3Array) -> Node3D:
	var root := Node3D.new()
	var maker := Human.new()
	maker.face_id = id
	# The fixture calls the headwear factory without running the full
	# avatar ready callback. Attach owned nodes so teardown frees them.
	maker.add_child(maker._body)
	maker.add_child(maker._leg_rig)
	maker._haircut(root, maker._material(Color("#514644")), scalp)
	maker.free()
	return root



func _check_ear_surface_cache() -> bool:
	Ear._ear_surfaces.clear()
	var hue := Color("#97664e")
	var count := Ear.PROFILES.size()
	for character in count:
		var first := Ear.mesh_pair(character, hue)
		var repeat := Ear.mesh_pair(character, hue)
		var direct := ArrayMesh.new()
		direct.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, Ear._paired_arrays(character, hue))
		var other := Ear.mesh_pair(character, Color("#bd8b71"))
		var arrays := first.surface_get_arrays(0)
		if (first == repeat or first.get_surface_count() != 1
				or first.get_aabb() != direct.get_aabb() or first.get_aabb() != repeat.get_aabb()
				or first.surface_get_format(0) != repeat.surface_get_format(0)
				or arrays != repeat.surface_get_arrays(0) or arrays != direct.surface_get_arrays(0)
				or first.get_faces() != other.get_faces()
				or arrays[Mesh.ARRAY_COLOR] == other.surface_get_arrays(0)[Mesh.ARRAY_COLOR]):
			return false
	var key := [0, hue]
	var first := Ear.mesh_pair(0, hue)
	for i in Ear.EAR_SURFACE_LIMIT:
		Ear.mesh_pair(i % count, Color8(44 + 11*i, 90, 62))
	if Ear._ear_surfaces.has(key) or Ear._ear_surfaces.size() != Ear.EAR_SURFACE_LIMIT:
		return false
	var rebuilt := Ear.mesh_pair(0, hue)
	return first != rebuilt and first.surface_get_arrays(0) == rebuilt.surface_get_arrays(0)



func _check_fitted_stroke_cache() -> bool:
	Human._face_strokes.clear()
	var maker := Human.new()
	maker.add_child(maker._body)
	maker.add_child(maker._leg_rig)
	maker.face_id = 3
	var dims: Vector4 = Human.HEADS[3]
	var face := Face.mesh(dims.z, dims.w, 3, Color.WHITE).get_faces()
	var probe := Probe.new(face)
	var first := maker._fitted_strokes(face, probe, 0.035, -0.002)
	var repeated := maker._fitted_strokes(face, Probe.new(face), 0.035, -0.002)
	var same: bool = (first.size() == 2 and first[0].size() == 2 + Human.BROW_STEPS
		and first[1].size() == first[0].size() and first == repeated
		and Human._face_strokes.size() == 1)
	for side in first.size():
		var neutral := maker._stroke_mesh(first[side][1]).surface_get_arrays(0)
		for pose in first[side].size():
			var a := maker._stroke_mesh(first[side][pose])
			var b := maker._stroke_mesh(repeated[side][pose])
			same = (same and a != b and a.get_surface_count() == 1 and b.get_surface_count() == 1
				and a.surface_get_arrays(0) == b.surface_get_arrays(0)
				and a.get_aabb() == b.get_aabb() and a.surface_get_format(0) == b.surface_get_format(0))
			if pose > 1:
				same = same and a.surface_get_arrays(0) != neutral
	for index in range(1, Human.FACE_STROKE_LIMIT + 1):
		var shifted := face.duplicate()
		for vertex in shifted.size():
			shifted[vertex].z -= 0.0007 * float(index)
		var result := maker._fitted_strokes(shifted, Probe.new(shifted), 0.035, -0.002)
		same = same and first[1][1] != result[1][1]
	if Human._face_strokes.size() != Human.FACE_STROKE_LIMIT:
		same = false
	for entry in Human._face_strokes:
		same = same and entry.triangles != face
	var rebuilt := maker._fitted_strokes(face, Probe.new(face), 0.035, -0.002)
	same = same and first == rebuilt
	maker.free()
	return same



func _check_neck_surface_cache() -> bool:
	Human._neck_surfaces.clear()
	var a := _neck_fixture()
	var b := _neck_fixture()
	var width: float = Human.BODY_PROFILES[2].x
	var coat := Color("#61574a")
	var complexion := Color("#a7785e")
	for actor in [a, b]:
		actor._neckline(actor._material(coat), actor._material(complexion), width)
	var collar1 := a._body.get_node("StreetCollar") as MeshInstance3D
	var collar2 := b._body.get_node("StreetCollar") as MeshInstance3D
	var neck1 := a._body.get_node("StreetNeck") as MeshInstance3D
	var neck2 := b._body.get_node("StreetNeck") as MeshInstance3D
	var same: bool = Human._neck_surfaces.size() == 1 and a._neck_rig != b._neck_rig
	for pair in [[collar1, collar2], [neck1, neck2]]:
		var x: MeshInstance3D = pair[0]
		var y: MeshInstance3D = pair[1]
		same = (same and x.mesh != y.mesh and x.material_override != y.material_override
			and x.mesh.surface_get_arrays(0) == y.mesh.surface_get_arrays(0)
			and x.mesh.surface_get_format(0) == y.mesh.surface_get_format(0)
			and x.custom_aabb == y.custom_aabb and x.transform == y.transform)
	same = same and neck1.skin != neck2.skin and neck1.skin.get_bind_count() == neck2.skin.get_bind_count()
	for joint in neck1.skin.get_bind_count():
		same = same and neck1.skin.get_bind_pose(joint) == neck2.skin.get_bind_pose(joint)
	a._head_pivot.rotation = Vector3(0.11, 0.24, -0.065)
	a._fit_neck()
	same = same and a._neck_rig.get_bone_pose(1) != b._neck_rig.get_bone_pose(1)
	var model := a._head_pivot.get_node("FaceSkin") as MeshInstance3D
	var rim := Face.neck_rim(model.mesh)
	var dims: Vector4 = Human.HEADS[2]
	var size := Vector3(dims.x, dims.y, 1.0)
	var pivot: Vector3 = a._head_pivot.position
	var original_width := lerpf(0.91, 1.12, inverse_lerp(0.88, 1.26, width))
	var expected: Array = Human._neck_surfaces[0].arrays
	for i in range(1, Human.NECK_SURFACE_LIMIT + 1):
		a._neck_join_surfaces(original_width + float(i) * 0.008, pivot, size, rim)
	same = same and Human._neck_surfaces.size() == Human.NECK_SURFACE_LIMIT
	for entry in Human._neck_surfaces:
		same = same and entry.width != original_width
	var rebuilt: Array = a._neck_join_surfaces(original_width, pivot, size, rim)
	same = same and rebuilt == expected
	var changed: Array = a._neck_join_surfaces(original_width, pivot + Vector3.UP * 0.002, size, rim)
	same = same and changed[1] != rebuilt[1] and changed[0] == rebuilt[0]
	a.free()
	b.free()
	return same


func _neck_fixture() -> Node3D:
	var actor := Human.new()
	actor.add_child(actor._body)
	actor.add_child(actor._leg_rig)
	actor.face_id = 2
	var spec: Vector4 = Human.HEADS[2]
	actor._head_pivot = actor._pivot(actor._body, Vector3(0, 1.535, 0))
	var skin := MeshInstance3D.new()
	skin.name = "FaceSkin"
	skin.mesh = Face.mesh(spec.z, spec.w, 2, Color.WHITE)
	actor._head_pivot.add_child(skin)
	return actor


func _check_stubble_patch() -> bool:
	var actor := Human.new()
	actor.add_child(actor._body)
	actor.add_child(actor._leg_rig)
	var exact := true
	for color in [Color("#965f49"), Color.WHITE, Color("#123456")]:
		var stock: Vector4 = Human.HEADS[3]
		var face := Face.mesh(stock.z, stock.w, 3, color).get_faces()
		var points := PackedVector3Array(Human.DOCK_STUBBLE_POINTS)
		var patch := actor._face_fit_patch(face, Human.MOUTH_FIT_BOTTOM, Human.MOUTH_FIT_TOP)
		var a := actor._face_line_mesh(points, Human.DOCK_STUBBLE_WIDTH, Probe.new(face), Human.DOCK_STUBBLE_OFFSET)
		var b := actor._face_line_mesh(points, Human.DOCK_STUBBLE_WIDTH, Probe.new(patch), Human.DOCK_STUBBLE_OFFSET)
		exact = exact and not patch.is_empty() and patch.size() < face.size() and a != b 			and a.surface_get_arrays(0) == b.surface_get_arrays(0) and a.get_aabb() == b.get_aabb()
	actor.free()
	return exact
