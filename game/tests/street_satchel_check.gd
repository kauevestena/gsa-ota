extends RefCounted
## Test the canvas against posed meshes rather than rest-pose boxes.

const Pedestrian = preload("res://street/pedestrian.gd")


static func verify(resident: Pedestrian) -> bool:
	var model := resident._avatar
	var bag := model._body.get_node_or_null("StreetSatchel") as MeshInstance3D
	var torso := model._body.get_node("StreetTorso") as MeshInstance3D
	if bag == null or bag.mesh.get_surface_count() != 1 or bag.mesh.get_faces().size() != 140 * 3:
		push_error("The commuter needs a single low-poly satchel")
		return false
	var bounds := bag.mesh.get_aabb()
	if not is_equal_approx(bounds.position.y, 0.914) or not is_equal_approx(bounds.end.y, 1.088):
		push_error("Keep the commuter's canvas depth and folded flap on the original bag surface")
		return false
	# Crest and gusset use the same skinned satchel; do not flatten its
	# folded flap onto the jacket or add a separate floating mesh.
	var channels: Array = bag.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = channels[Mesh.ARRAY_VERTEX]
	var tones: PackedColorArray = channels[Mesh.ARRAY_COLOR]
	var flap := 0
	var gusset := 0
	for i in points.size():
		if absf(points[i].y - 1.027) < 0.00001 and tones[i].r > 0.79:
			flap += 1
		if absf(points[i].y - 0.982) < 0.00001 and tones[i].r < 0.39:
			gusset += 1
	if flap < 2 or gusset < 2:
		push_error("Keep the turned canvas flap distinct from its darker side gussets")
		return false
	print("GSA_OTA_COMMUTER_CANVAS_FLAP_PASS")
	var arms: Array[MeshInstance3D] = []
	for shoulder in model._shoulders:
		for piece: MeshInstance3D in shoulder.find_children("*", "MeshInstance3D", true, false):
			arms.append(piece)
	var poses := PackedFloat32Array()
	var half := resident._legs[0].travel_time + resident._legs[0].turn_time
	for leg in 2:
		for i in 16:
			poses.append(leg * half + resident._legs[0].travel_time * (float(i) + 0.44) / 16.0)
		for i in 10:
			var ramp := resident._legs[0].ease_time * float(i) / 10.0
			poses.append(leg * half + ramp)
			poses.append(leg * half + resident._legs[0].travel_time - ramp)
			poses.append(leg * half + resident._legs[0].travel_time + resident._legs[0].turn_time * float(i) / 10.0)
	var smallest_relief := INF
	for time in poses:
		resident._sample_pose(time)
		var bag_faces := _triangles(bag)
		var garment := _triangles(torso)
		if not _crosses_edges(bag_faces, garment) and not _crosses_edges(garment, bag_faces):
			push_error("The satchel lost its jacket contact")
			return false
		var ray := model._body.to_global(Vector3(0.080, 0.999, -0.31))
		var from_front := model._body.global_basis.z.normalized()
		var bag_depth := _first_hit(ray, from_front, bag_faces)
		var torso_depth := _first_hit(ray, from_front, garment)
		var relief := torso_depth - bag_depth
		if is_inf(bag_depth) or is_inf(torso_depth) or relief < 0.020:
			push_error("The satchel front stopped reading as a raised bag: %.3f m" % relief)
			return false
		smallest_relief = minf(smallest_relief, relief)
		for arm in arms:
			var arm_faces := _triangles(arm)
			if _crosses_edges(bag_faces, arm_faces) or _crosses_edges(arm_faces, bag_faces):
				push_error("The satchel clipped through an arm")
				return false
	resident._sample_pose(resident._elapsed)
	print("Satchel fit: %d poses, at least %.1f mm relief at the front." % [poses.size(), smallest_relief * 1000.0])
	print("GSA_OTA_COMMUTER_SATCHEL_PASS")
	return true


static func _first_hit(origin: Vector3, forward: Vector3, tris: PackedVector3Array) -> float:
	var closest := INF
	for i in range(0, tris.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, forward, tris[i], tris[i + 1], tris[i + 2])
		if hit is Vector3:
			closest = minf(closest, origin.distance_to(hit))
	return closest


static func _triangles(mesh: MeshInstance3D) -> PackedVector3Array:
	var a := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := PackedVector3Array()
	if mesh.skin == null:
		for k in indices:
			out.push_back(mesh.global_transform * vertices[k])
		return out
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var rig := mesh.get_node(mesh.skeleton) as Skeleton3D
	var matrices: Array[Transform3D] = []
	for j in mesh.skin.get_bind_count():
		matrices.append(mesh.global_transform * rig.get_bone_global_pose(j) * mesh.skin.get_bind_pose(j))
	var skinned := PackedVector3Array()
	for k in vertices.size():
		var p := Vector3.ZERO
		for j in range(k * 4, k * 4 + 4):
			if weights[j] > 0.0:
				p += (matrices[bones[j]] * vertices[k]) * weights[j]
		skinned.append(p)
	for k in indices:
		out.push_back(skinned[k])
	return out


static func _crosses_edges(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	var a_bounds := AABB(a[0], Vector3.ZERO)
	for pt in a:
		a_bounds = a_bounds.expand(pt)
	for i in range(0, b.size(), 3):
		var q0 := b[i]
		var q1 := b[i + 1]
		var q2 := b[i + 2]
		if not AABB(q0, Vector3.ZERO).expand(q1).expand(q2).intersects(a_bounds):
			continue
		for n in range(0, a.size(), 3):
			for j in 3:
				var p0 := a[n + j]
				var p1 := a[n + (j + 1) % 3]
				if Geometry3D.segment_intersects_triangle(p0, p1, q0, q1, q2) != null:
					return true
	return false
