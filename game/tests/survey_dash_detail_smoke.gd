extends "res://tests/survey_door_art_smoke.gd"
## Actual E boarding followed by a fixed, test-only interior inspection camera.
## Remove only the decorative triangle indices; preserve the body and shadow mesh.

var _stock_mesh: ArrayMesh
var _body: MeshInstance3D
var _detail: ArrayMesh
var _stock_index_bytes: PackedByteArray
var _original_index_bytes: PackedByteArray


func _verify_skin(index: int) -> bool:
	if not super._verify_skin(index):
		return false
	_body = _car.get_node_or_null("SurveyBodyShell") as MeshInstance3D
	if _body == null or _body.mesh.get_surface_count() != 1:
		return _fail("Dashboard details must remain within the opaque shell")
	_detail = _body.mesh as ArrayMesh
	var arrays := _detail.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var old_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var stock := PackedInt32Array()
	var count := 0
	var tones := {}
	for i in range(0, old_indices.size(), 3):
		var ornament := true
		for j in 3:
			ornament = ornament and Car._is_dash_detail_vertex(positions[old_indices[i + j]])
		if ornament:
			count += 3
			for j in 3:
				var k := old_indices[i + j]
				if normals[k].z < 0.995:
					return _fail("Instrument face does not face the cabin")
				tones[colors[k].to_html(false)] = true
			# Degenerate only the exact ornament triangles, retaining the
			# original index-buffer length and the rest of its ordering.
			# In particular, keep the newer console's vertex/index layout.
			for j in 3:
				stock.append(old_indices[i])
		else:
			for j in 3:
				stock.append(old_indices[i + j])
	if count != Car.DASH_DETAIL_INDICES or tones.size() < 6:
		return _fail("Unexpected dashboard detail triangle count or tones: %s %s" % [count, tones.size()])
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		if _detail.shadow_mesh == null:
			return _fail("The dashboard should preserve its previous restricted shadow proxy")
		var proxy: PackedInt32Array = _detail.shadow_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		for i in proxy:
			if Car._is_dash_detail_vertex(positions[i]):
				return _fail("Decorative cabin triangles entered the shadow pass")
	arrays[Mesh.ARRAY_INDEX] = stock
	_stock_mesh = ArrayMesh.new()
	_stock_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_stock_mesh.shadow_mesh = _detail.shadow_mesh
	if not _output.is_empty():
		# Patch only the diagnostic mesh's raw GPU index buffer instead
		# of repacking its vertex/normal/color/tangent attributes.
		var surface := RenderingServer.mesh_get_surface(_detail.get_rid(), 0)
		_original_index_bytes = surface.get("index_data", PackedByteArray())
		var stride := _original_index_bytes.size() / old_indices.size()
		if (stride != 2 and stride != 4) or _original_index_bytes.size() != old_indices.size() * stride:
			return _fail("Could not verify dash index-buffer layout")
		_stock_index_bytes = _original_index_bytes.duplicate()
		for i in stock.size():
			if stride == 2:
				if _original_index_bytes.decode_u16(i * stride) != old_indices[i]:
					return _fail("Original packed dash indices mismatch")
				_stock_index_bytes.encode_u16(i * stride, stock[i])
			else:
				if _original_index_bytes.decode_u32(i * stride) != old_indices[i]:
					return _fail("Original packed dash indices mismatch")
				_stock_index_bytes.encode_u32(i * stride, stock[i])
	print("GSA_OTA_SURVEY_DASH_DETAIL_SCOPE_PASS %d" % index)
	return true


func _board(index: int) -> bool:
	if not await super._board(index):
		return false
	if index != 1:
		_body = null
		_stock_mesh = null
		_detail = null
		return true
	var camera := Camera3D.new()
	camera.name = "DashboardReviewCamera"
	camera.fov = 70.0
	camera.near = 0.04
	_car.add_child(camera)
	camera.position = Vector3(0.02, 0.60, 0.23)
	camera.look_at(_car.to_global(Vector3(0.0, 0.26, -0.655)), Vector3.UP)
	camera.make_current()
	if not _output.is_empty():
		paused = true
		await process_frame
		await RenderingServer.frame_post_draw
	var left := camera.unproject_position(_car.to_global(Vector3(-0.506, 0.260, -0.65)))
	var right := camera.unproject_position(_car.to_global(Vector3(0.612, 0.260, -0.65)))
	if not root.get_visible_rect().grow(-4).has_point(left) or not root.get_visible_rect().grow(-4).has_point(right) \
			or absf(left.x - right.x) < root.size.x * 0.45:
		return _fail("Instrument inspection camera did not frame the complete fascia")
	if not _output.is_empty():
		var bounds := Rect2(left, Vector2.ZERO)
		for x in [-0.510, 0.615]:
			for y in [0.210, 0.303]:
				for z in [-0.654, -0.645]:
					bounds = bounds.expand(camera.unproject_position(_car.to_global(Vector3(x, y, z))))
		bounds = bounds.grow(4)
		var before: Image
		paused = true
		for phase in ["before", "after", "restored"]:
			var packed := _original_index_bytes if phase == "after" else _stock_index_bytes
			RenderingServer.mesh_surface_update_index_region(_detail.get_rid(), 0, 0, packed)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			if shot == null or (phase != "restored" and shot.save_png(_output.path_join("survey-dash-detail-%s.png" % phase)) != OK):
				return _fail("Could not capture the dashboard inspection")
			if phase == "before":
				before = shot
			elif phase == "restored":
				if shot.get_data() != before.get_data():
					return _fail("Dashboard stock restoration is not pixel-exact")
				print("GSA_OTA_SURVEY_DASH_DETAIL_RESTORE_PASS")
			else:
				var changed := 0
				for y in shot.get_height():
					for x in shot.get_width():
						if before.get_pixel(x, y) != shot.get_pixel(x, y):
							if not bounds.has_point(Vector2(x, y)):
								return _fail("Dashboard comparison changed pixels outside its projected fascia")
							changed += 1
				if changed < 80:
					return _fail("Dashboard instrumentation is not visible in the inspection")
				print("Dashboard inspection changed %d pixels within %s" % [changed, bounds])
				print("GSA_OTA_SURVEY_DASH_DETAIL_NATIVE_PASS")
		# Restore exactly the original packed geometry before returning
		# to the normal camera; A/B/A must already have matched stock.
		RenderingServer.mesh_surface_update_index_region(_detail.get_rid(), 0, 0, _original_index_bytes)
		await RenderingServer.frame_post_draw
		paused = false
	_body.mesh = _detail
	current_scene.get_node("Camera").make_current()
	camera.queue_free()
	_body = null
	_stock_mesh = null
	_detail = null
	print("GSA_OTA_SURVEY_DASH_DETAIL_FRAMING_PASS")
	return true
