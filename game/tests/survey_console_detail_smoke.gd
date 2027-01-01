extends "res://tests/survey_door_art_smoke.gd"
## Actual E boarding followed by a fixed, test-only interior inspection camera.
## Remove only the decorative triangle indices; preserve the body and shadow mesh.

var _stock_mesh: ArrayMesh
var _body: MeshInstance3D
var _detail: ArrayMesh


func _verify_skin(index: int) -> bool:
	if not super._verify_skin(index):
		return false
	_body = _car.get_node_or_null("SurveyBodyShell") as MeshInstance3D
	if _body == null or _body.mesh.get_surface_count() != 1:
		return _fail("Console details must remain within the opaque shell")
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
			ornament = ornament and Car._is_console_detail_vertex(positions[old_indices[i + j]])
		if ornament:
			count += 3
			for j in 3:
				var k := old_indices[i + j]
				if not is_equal_approx(normals[k].length(),1.0):
					return _fail("Cabin trim needs finite unit normals")
				tones[colors[k].to_html(false)] = true
		else:
			for j in 3:
				stock.append(old_indices[i + j])
	if count != Car.CONSOLE_DETAIL_INDICES or tones.size() < 6:
		return _fail("Unexpected console detail triangle count or tones: %s %s" % [count, tones.size()])
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		if _detail.shadow_mesh == null:
			return _fail("The console should preserve its previous restricted shadow proxy")
		var proxy: PackedInt32Array = _detail.shadow_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		for i in proxy:
			if Car._is_console_detail_vertex(positions[i]):
				return _fail("Decorative cabin triangles entered the shadow pass")
	arrays[Mesh.ARRAY_INDEX] = stock
	_stock_mesh = ArrayMesh.new()
	_stock_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_stock_mesh.shadow_mesh = _detail.shadow_mesh
	print("GSA_OTA_SURVEY_CONSOLE_DETAIL_SCOPE_PASS %d" % index)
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
	camera.name = "ConsoleReviewCamera"
	camera.fov = 55.0
	camera.near = 0.04
	_car.add_child(camera)
	camera.position = Vector3(0.02, 0.55, 0.53)
	camera.look_at(_car.to_global(Vector3(0.0, -0.04, -0.16)), Vector3.UP)
	camera.make_current()
	if not _output.is_empty():
		paused = true
		await process_frame
		await RenderingServer.frame_post_draw
	var left := camera.unproject_position(_car.to_global(Vector3(-0.104, -0.084, -0.345)))
	var right := camera.unproject_position(_car.to_global(Vector3(0.104, -0.084, -0.345)))
	print("Console diagnostic projection ",left," ",right," viewport ",root.get_visible_rect()," width ",absf(left.x-right.x)," behind ",camera.is_position_behind(_car.to_global(Vector3(0.0,-0.228,0.385))))
	if camera.is_position_behind(_car.to_global(Vector3(0.0,-0.228,0.385))) or not root.get_visible_rect().grow(-4).has_point(left) or not root.get_visible_rect().grow(-4).has_point(right) \
			or absf(left.x - right.x) < root.get_visible_rect().size.x * 0.09:
		return _fail("Console camera did not frame the trim")
	if not _output.is_empty():
		var bounds := Rect2(left, Vector2.ZERO)
		for x in [-0.104,0.104]:
			for y in [-0.228,0.102]:
				for z in [-0.525,0.385]:
					bounds = bounds.expand(camera.unproject_position(_car.to_global(Vector3(x, y, z))))
		bounds = bounds.grow(4)
		var before: Image
		paused = true
		for phase in ["before", "after", "restored"]:
			_body.mesh = _detail if phase == "after" else _stock_mesh
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			if shot == null or (phase != "restored" and shot.save_png(_output.path_join("survey-console-detail-%s.png" % phase)) != OK):
				return _fail("Could not capture the console inspection")
			if phase == "before":
				before = shot
			elif phase == "restored":
				if shot.get_data() != before.get_data():
					return _fail("A/B/A console stock reconstruction is not pixel-exact")
				print("GSA_OTA_SURVEY_CONSOLE_DETAIL_RESTORE_PASS")
			else:
				var changed := 0
				for y in shot.get_height():
					for x in shot.get_width():
						if before.get_pixel(x, y) != shot.get_pixel(x, y):
							if not bounds.has_point(Vector2(x, y)):
								return _fail("Console comparison changed pixels outside its projected trim")
							changed += 1
				if changed < 80:
					return _fail("Console trim is not visible in the inspection")
				print("Console inspection changed %d pixels within %s" % [changed, bounds])
				print("GSA_OTA_SURVEY_CONSOLE_DETAIL_NATIVE_PASS")
		paused = false
	_body.mesh = _detail
	current_scene.get_node("Camera").make_current()
	camera.queue_free()
	_body = null
	_stock_mesh = null
	_detail = null
	print("GSA_OTA_SURVEY_CONSOLE_DETAIL_FRAMING_PASS")
	return true
