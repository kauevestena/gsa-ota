extends RefCounted
## Evidence-only. The explicit registration points exclude visible materials,
## decals, moving geometry, and every node with a special shadow shader.
const CASTERS := &"gsa_private_static_shadow_source"


func install(street: Node3D, mode: String) -> bool:
	if mode not in ["stock", "building", "sector"]:
		return false
	var groups := {}
	var total := Vector2i.ZERO
	for child: Node in street.find_children("*", "MeshInstance3D", true, false):
		var instance := child as MeshInstance3D
		if not instance.has_meta(CASTERS):
			continue
		var material := instance.material_override as StandardMaterial3D
		if material == null or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
				or material.cull_mode != BaseMaterial3D.CULL_BACK or material.grow \
				or material.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED \
				or material.proximity_fade_enabled or material.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED \
				or instance.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
				or instance.layers != 1 or instance.extra_cull_margin != 0.0 \
				or instance.visibility_range_begin != 0.0 or instance.visibility_range_end != 0.0 \
				or instance.mesh.get_surface_count() != 1:
			return false
		var xf := street.global_transform.affine_inverse() * instance.global_transform
		var basis := xf.basis
		if not is_equal_approx(basis.determinant(), 1.0) or not basis.is_equal_approx(basis.orthonormalized()):
			return false
		var a: Array = instance.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		if points.is_empty() or points.size() != normals.size() or indices.is_empty() or indices.size() % 3:
			return false
		var lot := instance.get_parent() as Node3D
		if lot.name == &"DepotWaterTower":
			lot = lot.get_parent() as Node3D
		var group: Variant = lot.name if mode != "sector" else _sector(lot.position)
		if not groups.has(group):
			groups[group] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array(), []]
		var g: Array = groups[group]
		var base: int = g[0].size()
		for i in points.size():
			g[0].append(xf * points[i])
			g[1].append(basis * normals[i])
		for i: int in indices:
			g[2].append(base + i)
		g[3].append(instance)
		total += Vector2i(1, indices.size() / 3)
	if total.x < 20 or groups.size() < 3:
		return false
	if mode != "stock":
		for key: Variant in groups:
			var group: Array = groups[key]
			if group[3].size() < 2:
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = group[0]
			arrays[Mesh.ARRAY_NORMAL] = group[1]
			arrays[Mesh.ARRAY_INDEX] = group[2]
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var proxy := MeshInstance3D.new()
			proxy.name = "PrivateStaticShadowCluster"
			proxy.mesh = mesh
			proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			street.add_child(proxy, true)
			for source: MeshInstance3D in group[3]:
				source.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("GSA_PRIVATE_STATIC_SHADOW_INVENTORY ", JSON.stringify({
		"mode": mode, "casters": total.x, "triangles": total.y,
		"groups": groups.values().map(func(group: Array): return group[3].size())}))
	return true


func _sector(p: Vector3) -> String:
	if absf(p.z) > 30.0:
		return "north" if p.z < 0.0 else "south"
	if absf(p.x) > 30.0:
		return "outer-west" if p.x < 0.0 else "outer-east"
	return "inner-west" if p.x < 0.0 else "inner-east"
