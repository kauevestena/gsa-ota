extends "res://tests/street_cast_review.gd"
## Compare both original models in a fixed frame from the stock keyboard route.

const VIEW := Vector2i(960, 540)
const OLD_RINGS: Array[Vector4] = [
	Vector4(0.095, 0.084, 0.092, 0.002), Vector4(0.161, 0.088, 0.094, 0.005),
	Vector4(0.213, 0.073, 0.086, 0.000), Vector4(0.234, 0.046, 0.048, -0.010),
	Vector4(0.242, 0.006, 0.009, -0.013),
]
var _census := "--census-only" in OS.get_cmdline_user_args()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Missing ordinary Street focus")
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var resident := current_scene.get_node("Pedestrians").get_child(0) as Node3D
	var model: Node3D = resident.get_node("StreetHuman")
	var hair := model._head_pivot.get_node("Headwear/HairShell") as MeshInstance3D
	var stock_arrays: Array = model._hair_shell_arrays(OLD_RINGS, 1, 14, PackedVector3Array())
	var stock := ArrayMesh.new()
	stock.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stock_arrays)
	var new_hair := hair.mesh as ArrayMesh
	var old_points: PackedVector3Array = stock.get_faces()
	var new_points: PackedVector3Array = new_hair.get_faces()
	if model.face_id != 1 or old_points.size() != new_points.size() or new_hair.get_surface_count() != 1:
		return _fail("The original silver sweep must retain its single surface and triangles")
	var fixed := 0
	var changed := 0
	for i in old_points.size():
		if old_points[i] == new_points[i]:
			fixed += 1
		elif old_points[i].y > 0.185 and new_points[i].y <= old_points[i].y + 0.001 				and old_points[i].distance_to(new_points[i]) < 0.015:
			changed += 1
		else:
			return _fail("The crown revision changed the fixed temples or roots")
	var lower := stock.get_aabb().end.y - new_hair.get_aabb().end.y
	if fixed != 210 or changed != 252 or lower < 0.009 or lower > 0.012:
		return _fail("The crown must shed about 10 mm and keep the original hairline")
	print("GSA_OTA_SILVER_CROWN_SCOPE_PASS ", [fixed, changed, lower])
	if "--geometry-only" in OS.get_cmdline_user_args():
		quit(0)
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("An ordinary graphical camera is required")
	var camera := root.get_camera_3d()
	var sun := Vector3.ZERO
	for light in current_scene.get_children():
		if light is DirectionalLight3D and light.shadow_enabled:
			sun = light.global_basis.z
			break
	if sun.y < 0.15:
		return _fail("The matched street needs its original sun")
	RenderingServer.render_loop_enabled = false
	_key(KEY_D, true)
	for i in 59:
		await physics_frame
	_key(KEY_D, false)
	_key(KEY_W, true)
	var near := false
	for tick in 300:
		await physics_frame
		if not _can_frame(walker, camera, model, 5.78, 6.22, -1.0):
			continue
		if _capture_view(hair, stock, new_hair, camera, sun, "near"):
			near = true
			break
	_key(KEY_W, false)
	var face := false
	for tick in 2200:
		await physics_frame
		if not _can_frame(walker, camera, model, 6.5, 8.5, 0.70):
			continue
		if _capture_view(hair, stock, new_hair, camera, sun, "return"):
			face = true
			break
	hair.mesh = new_hair
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
	if not near or not face:
		return _fail("Need both the stock near and return views with the shorter silhouette")
	print("GSA_OTA_SILVER_CROWN_FRAMING_PASS 2" if _census else "GSA_OTA_SILVER_CROWN_NATIVE_PASS 2")
	quit(0)


func _can_frame(walker: CharacterBody3D, camera: Camera3D, model: Node3D,
		lower: float, upper: float, facing: float) -> bool:
	if root.get_camera_3d() != camera or not walker.is_on_floor():
		return false
	var feet := model.to_global(Vector3(0, 0.04, 0))
	var head := model.to_global(Vector3(0, 1.72, 0))
	var depth := -(camera.global_transform.affine_inverse() * feet).z
	return depth >= lower and depth <= upper and (-model.global_basis.z).dot(
		feet.direction_to(camera.global_position)) >= facing and _readable(walker, camera, feet, head, depth)


func _capture_view(hair: MeshInstance3D, stock: ArrayMesh, new_hair: ArrayMesh,
		camera: Camera3D, sun: Vector3, label: String) -> bool:
	var hair_crop := Rect2()
	var shade_crop := Rect2()
	var space := hair.get_world_3d().direct_space_state
	for mesh: ArrayMesh in [stock, new_hair]:
		for i in 8:
			var world := hair.to_global(mesh.get_aabb().get_endpoint(i))
			var pix := camera.unproject_position(world)
			hair_crop = Rect2(pix, Vector2.ONE) if hair_crop == Rect2() else hair_crop.expand(pix)
			var ray := PhysicsRayQueryParameters3D.create(world, world - sun * 8.0)
			var hit := space.intersect_ray(ray)
			if not hit.is_empty() and not camera.is_position_behind(hit.position):
				var shade := camera.unproject_position(hit.position)
				shade_crop = Rect2(shade, Vector2.ONE) if shade_crop == Rect2() else shade_crop.expand(shade)
	if hair_crop.size.x < 9.0 or hair_crop.size.y < 7.0:
		return false
	if _census:
		print("GSA_OTA_SILVER_CROWN_FRAME ", JSON.stringify([label, str(hair_crop)]))
		return true
	hair.mesh = stock
	var before := _pixels()
	hair.mesh = new_hair
	var after := _pixels()
	hair.mesh = stock
	var repeat := _pixels()
	hair.mesh = new_hair
	if before.is_empty() or after.size() != before.size() or before != repeat:
		return false
	var local := Rect2i(hair_crop.grow(4))
	var shade_area := Rect2i(shade_crop.grow(5))
	var rgb := before.size() / (VIEW.x * VIEW.y)
	var changed := 0
	var other := 0
	for pix in VIEW.x * VIEW.y:
		var coord := Vector2i(pix % VIEW.x, pix / VIEW.x)
		var offset := pix * rgb
		var difference := maxi(absi(before[offset] - after[offset]), maxi(
			absi(before[offset + 1] - after[offset + 1]), absi(before[offset + 2] - after[offset + 2])))
		if difference > 0 and not local.has_point(coord) \
				and (shade_crop == Rect2() or not shade_area.has_point(coord)):
			other += 1
		if difference >= 10 and local.has_point(coord):
			changed += 1
	if other != 0:
		printerr("Silver hair changed outside its head/physical cast shadow: ", other)
		return false
	if changed >= 8:
		print("GSA_OTA_SILVER_CROWN_RASTER ", JSON.stringify([label, changed, other]))
	return changed >= 8


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var shot := root.get_texture().get_image()
	return shot.get_data() if shot != null and shot.get_size() == VIEW else PackedByteArray()
