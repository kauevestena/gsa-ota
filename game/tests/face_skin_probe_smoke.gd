extends SceneTree
## Conservative broad-phase results must exactly match the original full scan.

const Probe = preload("res://street/face_skin_probe.gd")
const Face = preload("res://street/street_face.gd")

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
