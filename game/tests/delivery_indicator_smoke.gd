extends SceneTree
## Check the original fleet mesh and normal accepted Depot Quarter motion.

const Ambient = preload("res://street/ambient_car.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var van: Ambient = current_scene.get_node("TrafficDockVan")
	var other: Ambient = current_scene.get_node("TrafficEast")
	var hatch: Ambient = current_scene.get_node("TrafficWest")
	var hatch_lamp := hatch.get_node("TrafficHatchback") as MeshInstance3D
	var sedan_lamp := other.get_node("TrafficSedan") as MeshInstance3D
	var lamp := van.get_node("TrafficDelivery") as MeshInstance3D
	var arrays := lamp.mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var front := Vector2i.ZERO
	var tail := Vector2i.ZERO
	for i in range(0, indices.size(), 3):
		var tag := tags[indices[i]].y
		if absf(tag) != 0.25:
			continue
		var rear := points[indices[i]].z > 0.0
		for j in range(3):
			var index := indices[i + j]
			var point := points[index]
			if tags[index] != Vector2(1.0, tag) or point.x * tag <= 0.11 or absf(point.z) < 1.60:
				return _fail("A turn lamp tag reached the wrong side, trim, or wheels")
		if rear:
			tail[int(tag > 0.0)] += 1
		else:
			front[int(tag > 0.0)] += 1
	if front != Vector2i(2, 2) or tail != Vector2i(4, 4) or lamp.mesh.get_surface_count() != 1:
		return _fail("Keep the existing amber lamp triangles in the opaque fleet batch")
	var hatch_mesh := hatch_lamp.mesh.surface_get_arrays(0)
	var hatch_indices: PackedInt32Array = hatch_mesh[Mesh.ARRAY_INDEX]
	var hatch_points: PackedVector3Array = hatch_mesh[Mesh.ARRAY_VERTEX]
	var hatch_tags: PackedVector2Array = hatch_mesh[Mesh.ARRAY_TEX_UV2]
	var hatch_front := Vector2i.ZERO
	var hatch_tail := Vector2i.ZERO
	for i in range(0, hatch_indices.size(), 3):
		var tag := hatch_tags[hatch_indices[i]].y
		if absf(tag) != 0.25:
			continue
		for j in range(3):
			var index := hatch_indices[i+j]
			var point := hatch_points[index]
			if hatch_tags[index] != Vector2(1.0, tag) or absf(point.z) < 1.55 or point.x * tag < 0.12:
				return _fail("A compact lamp reached trim, wheels, or the wrong side")
		if hatch_points[hatch_indices[i]].z > 0.0:
			hatch_tail[int(tag>0.0)] += 1
		else:
			hatch_front[int(tag>0.0)] += 1
	if hatch_front != Vector2i(4,4) or hatch_tail != Vector2i(4,4) or hatch_lamp.mesh.get_surface_count() != 1:
		return _fail("Tag only the compact's existing front and rear amber lamp wraps")
	var sedan_mesh := sedan_lamp.mesh.surface_get_arrays(0)
	var sedan_indices: PackedInt32Array = sedan_mesh[Mesh.ARRAY_INDEX]
	var sedan_points: PackedVector3Array = sedan_mesh[Mesh.ARRAY_VERTEX]
	var sedan_tags: PackedVector2Array = sedan_mesh[Mesh.ARRAY_TEX_UV2]
	var sedan_front := Vector2i.ZERO
	var sedan_tail := Vector2i.ZERO
	var outer := 0.0
	var inner := 1.0
	for i in range(0, sedan_indices.size(), 3):
		var tag := sedan_tags[sedan_indices[i]].y
		if absf(tag) != 0.25:
			continue
		for j in range(3):
			var index := sedan_indices[i+j]
			var point := sedan_points[index]
			if sedan_tags[index] != Vector2(1.0, tag) or absf(point.z) < 1.60 or point.x * tag < 0.08:
				return _fail("A sedan signal reached a wheel, trim or the wrong side")
			if point.z < -1.90:
				inner = minf(inner, absf(point.x))
				outer = maxf(outer, absf(point.x))
				if point.y < -0.031 or point.y > 0.011:
					return _fail("The wider signal overlapped the sedan lamp carrier")
		if sedan_points[sedan_indices[i]].z > 0.0:
			sedan_tail[int(tag>0.0)] += 1
		else:
			sedan_front[int(tag>0.0)] += 1
	if sedan_front != Vector2i(2,2) or sedan_tail != Vector2i(4,4) or sedan_lamp.mesh.get_surface_count() != 1 \
			or not is_equal_approx(outer-inner,0.141):
		return _fail("Tag only the sedan's existing front marker and rear wrap")
	var sedan_signals := Vector2i.ZERO
	var sedan_matches := 0
	var sedan_straight := 0
	var signals := Vector2i.ZERO
	var hatch_signals := Vector2i.ZERO
	var hatch_matches := 0
	var hatch_straight := 0
	var straight := 0
	var shader_matches := 0
	var south_corner_heading := 0.0
	var last_heading := van.rotation.y
	var trace := HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	for i in range(2150):
		await physics_frame
		var lit := van._turn_lit
		var intended := van._turn_side
		var p := van.global_position
		if lit != 0.0 and lit != intended:
			return _fail("Van lamps only light the accepted side")
		var sedan_lit := other._turn_lit
		var sedan_side := other._turn_side
		if sedan_lit != 0.0 and sedan_lit != sedan_side:
			return _fail("The sedan signalled the opposite side")
		if sedan_lamp.get_instance_shader_parameter(&"delivery_turn") == sedan_lit:
			sedan_matches += 1
		var sedan_position := other.global_position
		if sedan_position.x < -16.0 and sedan_position.z > 22.0 and sedan_side > 0.0:
			sedan_signals[int(sedan_lit != 0.0)] += 1
		if absf(sedan_position.x) > 15.5 and absf(sedan_position.z) < 18.0:
			sedan_straight += 1
			if sedan_lit != 0.0:
				return _fail("The sedan must not signal on the straight")
		var compact_lit := hatch._turn_lit
		var compact_side := hatch._turn_side
		if compact_lit != 0.0 and compact_lit != compact_side:
			return _fail("The compact signalled the opposite side")
		if hatch_lamp.get_instance_shader_parameter(&"delivery_turn") == compact_lit:
			hatch_matches += 1
		var hp := hatch.global_position
		if hp.x < -16.0 and hp.z > 22.0 and compact_side > 0.0:
			hatch_signals[int(compact_lit != 0.0)] += 1
		if absf(hp.x) > 15.5 and absf(hp.z) < 18.0:
			hatch_straight += 1
			if compact_lit != 0.0:
				return _fail("The compact must not signal on the straight")
		if p.x < -16.0 and p.z > 22.0 and intended > 0.0:
			signals[int(lit != 0.0)] += 1
			south_corner_heading += angle_difference(last_heading, van.rotation.y)
		if absf(p.x) > 15.5 and absf(p.z) < 18.0:
			straight += 1
			if lit != 0.0:
				return _fail("Lane merges and straights must not flash")
		last_heading = van.rotation.y
		trace.update(var_to_bytes([van.global_transform, hatch.global_transform, other.global_transform]))
		if lamp.get_instance_shader_parameter(&"delivery_turn") == lit:
			shader_matches += 1
	if min(signals.x, signals.y) < 18 or south_corner_heading > -0.30 or straight < 120 or shader_matches != 2150:
		return _fail("The amber pulse must lead accepted right-turn motion and settle on the straight")
	if min(hatch_signals.x, hatch_signals.y) < 18 or hatch_straight < 120 or hatch_matches != 2150:
		return _fail("The compact's lamps must pulse at an actual corner and remain quiet on straight roads")
	if min(sedan_signals.x, sedan_signals.y) < 18 or sedan_straight < 120 or sedan_matches != 2150:
		return _fail("The sedan's lamps must pulse at a corner and remain quiet on straight roads")
	print("GSA_OTA_SEDAN_INDICATOR_PASS %s" % [sedan_signals])
	print("GSA_OTA_COMPACT_INDICATOR_PASS %s" % [hatch_signals])
	print("GSA_OTA_DELIVERY_INDICATOR_PASS %s trace %s" % [signals, trace.finish().hex_encode()])
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
