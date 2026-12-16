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
	var other: Ambient = current_scene.get_node("TrafficWest")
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
	var signals := Vector2i.ZERO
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
		if other._turn_lit != 0.0 or (lit != 0.0 and lit != intended):
			return _fail("Only the turning delivery van should light a single side")
		if p.x < -16.0 and p.z > 22.0 and intended > 0.0:
			signals[int(lit != 0.0)] += 1
			south_corner_heading += angle_difference(last_heading, van.rotation.y)
		if absf(p.x) > 15.5 and absf(p.z) < 18.0:
			straight += 1
			if lit != 0.0:
				return _fail("Lane merges and straights must not flash")
		last_heading = van.rotation.y
		trace.update(var_to_bytes([van.global_transform, other.global_transform]))
		if lamp.get_instance_shader_parameter(&"delivery_turn") == lit:
			shader_matches += 1
	if min(signals.x, signals.y) < 18 or south_corner_heading > -0.30 or straight < 120 or shader_matches != 2150:
		return _fail("The amber pulse must lead accepted right-turn motion and settle on the straight")
	print("GSA_OTA_DELIVERY_INDICATOR_PASS %s trace %s" % [signals, trace.finish().hex_encode()])
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
