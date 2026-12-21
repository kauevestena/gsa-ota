extends RefCounted
## Diagnostic: original transforms, material and box geometry; only partition bounds.
const Layout = preload("res://street/outer_blocks.gd")


func install(street: Node3D, mode: String) -> bool:
	if mode not in ["stock", "side", "building"]:
		return false
	var owner := street.get_node("OuterBlocks")
	var stock := owner.get_node("OuterFacadeWindows") as MultiMeshInstance3D
	var mesh := stock.multimesh
	if mesh == null or mesh.instance_count < 200 or mesh.use_colors or mesh.use_custom_data \
			or mesh.visible_instance_count != -1 or stock.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return false
	var by_building := []
	# Rebuild the exact sequential ranges in the authoring loop; no geometry inference.
	var expected: Array[Transform3D] = []
	for i in Layout.BLOCKS.size():
		var start := expected.size()
		owner._add_inward_windows(expected, Layout.BLOCKS[i][0], Layout.BLOCKS[i][1], i % 3)
		by_building.append(Vector2i(start, expected.size()))
	if mesh.instance_count != expected.size():
		return false
	# The headless dummy renderer returns identity on MultiMesh readback.
	# Its check uses authored transforms; actual native runs attest live ones.
	var sampled := expected.duplicate()
	if DisplayServer.get_name() != "headless":
		for i in mesh.instance_count:
			var exact := mesh.get_instance_transform(i)
			if not exact.is_equal_approx(expected[i]):
				return false
			sampled[i] = exact
	var groups := {}
	for i in by_building.size():
		var span: Vector2i = by_building[i]
		if span.x == span.y:
			continue
		var first: Transform3D = sampled[span.x]
		var facing := first.basis.z.normalized()
		var group := i if mode != "side" else roundi(facing.x) + 2 * roundi(facing.z)
		if not groups.has(group):
			groups[group] = []
		for j in range(span.x, span.y):
			groups[group].append(sampled[j])
	if groups.size() != (4 if mode == "side" else Layout.BLOCKS.size()):
		return false

	if mode != "stock":
		for group in groups.values():
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = mesh.mesh
			batch.instance_count = group.size()
			for i in group.size():
				batch.set_instance_transform(i, group[i])
			var holder := MultiMeshInstance3D.new()
			holder.multimesh = batch
			holder.material_override = stock.material_override
			holder.cast_shadow = stock.cast_shadow
			holder.layers = stock.layers
			holder.transform = stock.transform
			owner.add_child(holder)
		stock.hide()
	print("GSA_PRIVATE_OUTER_WINDOW_INVENTORY ", JSON.stringify({
		"mode":mode, "casters":mesh.instance_count, "triangles":mesh.instance_count * 12,
		"groups": groups.values().map(func(group: Array): return group.size())}))
	return true
