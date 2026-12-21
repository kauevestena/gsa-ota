extends "res://tests/street_cast_review.gd"
const Wardrobe = preload("res://street/street_wardrobe.gd")
const BASE := Color("#3a625d")
const VIEW := Vector2i(960, 540)
const FRAMES := [495, 513, 531, 555, 582]
var _scope_only := "--scope-only" in OS.get_cmdline_user_args()


func _run() -> void:
	var pigment := Wardrobe.cloth_tone(BASE, 3, false)
	var live_image := Wardrobe.track_sleeve_texture(pigment).get_image()
	var painted := Wardrobe._paint_track_sleeve(pigment)
	var original := _original_cuff(live_image, pigment)
	if live_image.get_data() != painted.get_data() or not _scope(original, live_image):
		return _fail("The new cuff did not stay on the original baked sleeve swatch")
	print("GSA_OTA_TRACK_CUFF_SCOPE_PASS 448")
	if _scope_only:
		quit()
		return
	if DisplayServer.get_name() == "headless":
		return _fail("The ordinary-camera cuff check needs a renderer")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var actor := current_scene.get_node("Walker") as CharacterBody3D
	var resident := current_scene.get_node("Pedestrians").get_child(3) as Node3D
	var model = resident.get_node("StreetHuman")
	var camera := root.get_camera_3d()
	if model.outfit_id != "track jacket" or camera == null:
		return _fail("Expected the ordinary track resident and walking camera")
	RenderingServer.render_loop_enabled = false
	_key(KEY_D, true)
	for i in 445:
		await physics_frame
	_key(KEY_D, false)
	_key(KEY_W, true)
	var bands := {"near": false, "pass": false}
	var witness_sides := {}
	var old_texture := ImageTexture.create_from_image(original)
	for i in 600:
		if i == 520:
			_key(KEY_W, false)
		await physics_frame
		if i not in FRAMES or not actor.is_on_floor() or camera != root.get_camera_3d():
			continue
		var head: Vector3 = model.to_global(Vector3.UP * 1.72)
		var feet: Vector3 = model.to_global(Vector3.UP * 0.045)
		var distance := -(camera.global_transform.affine_inverse() * feet).z
		var band := "near" if distance < 4.0 else "pass"
		if bands[band] or distance < 3.0 or distance > 6.0 or not _readable(actor, camera, feet, head, distance):
			continue
		for side in 2:
			var sleeve: MeshInstance3D = model._shoulders[side].get_node("Sleeve")
			var cuff := _wrist(sleeve, camera)
			if witness_sides.has(side) or cuff.size.x * cuff.size.y < 35.0 or not root.get_visible_rect().grow(-8).encloses(cuff):
				continue
			var material := sleeve.material_override as StandardMaterial3D
			if material == null or material.albedo_texture.get_image().get_data() != live_image.get_data():
				return _fail("Live track sleeve is not using the verified baked swatch")
			var count := await _pixels(sleeve, camera, old_texture, Rect2i(cuff.grow(6)), i, side)
			if count < 0:
				return _fail("Cuff comparison was unstable or changed pixels outside the wrist")
			print("Track cuff %s %.2f m side %d: %d visible RGB pixels." % [band, distance, side, count])
			if count >= 6:
				bands[band] = true
				witness_sides[side] = true
				break
		if bands.near and bands.pass:
			break
	_key(KEY_W, false)
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	await process_frame
	if not (bands.near and bands.pass) or witness_sides.size() != 2:
		return _fail("The cuffs did not read during both ordinary-camera passes")
	print("GSA_OTA_TRACK_CUFF_NATIVE_PASS 2")
	quit()


func _original_cuff(revised: Image, base: Color) -> Image:
	var stock := revised.duplicate() as Image
	var y := 89
	var wash := 0.032 * sin(PI * y / 96.0)
	var taper := smoothstep(7.0, 16.0, y) * (1.0 - smoothstep(87.0, 90.0, y))
	var piping := base.lerp(Color("#b8bea4"), 0.83)
	for x in 64:
		var edge := mini(x, 63 - x)
		var grain := (float((x * 13 + y * 17 + x * y * 3) % 13) - 6.0) / 520.0
		var tone := base.lightened(wash + maxf(0.0, grain)).darkened(maxf(0.0, -grain))
		if edge >= 3 and edge <= 6:
			tone = tone.lerp(piping.darkened(0.13 if edge == 3 or edge == 6 else 0.0), taper)
		stock.set_pixel(x, y, tone)
	for row in range(90, 96):
		stock.fill_rect(Rect2i(0, row, 64, 1), base.darkened(0.18 if row % 2 == 0 else 0.12))
	stock.generate_mipmaps()
	return stock


func _scope(stock: Image, trial: Image) -> bool:
	if trial.get_size() != Vector2i(64, 96) or not trial.has_mipmaps():
		return false
	var changed := 0
	for y in 96:
		for x in 64:
			if stock.get_pixel(x, y) == trial.get_pixel(x, y):
				continue
			if y < 89:
				return false
			changed += 1
	var offset := trial.get_mipmap_offset(2)
	var old_mip := Image.create_from_data(16, 24, false, Image.FORMAT_RGB8, stock.get_data().slice(offset, offset + 1152))
	var new_mip := Image.create_from_data(16, 24, false, Image.FORMAT_RGB8, trial.get_data().slice(offset, offset + 1152))
	return changed == 448 and absf(old_mip.get_pixel(4, 23).get_luminance() - new_mip.get_pixel(4, 23).get_luminance()) >= 0.025


func _pixels(sleeve: MeshInstance3D, camera: Camera3D, old_texture: ImageTexture, crop: Rect2i,
		tick: int, side: int) -> int:
	var live := sleeve.material_override as StandardMaterial3D
	var old := live.duplicate() as StandardMaterial3D
	old.albedo_texture = old_texture
	var anchor := sleeve.global_transform
	var eye := camera.global_transform
	paused = true
	# Flush the actual skeleton queued by the last walking frame before
	# swapping textures, without allowing the scene or camera to advance.
	var rig := sleeve.get_node(sleeve.skeleton) as Skeleton3D
	rig.force_update_all_bone_transforms()
	RenderingServer.render_loop_enabled = true
	await _draw()
	sleeve.material_override = old
	var a := await _settled_draw()
	sleeve.material_override = live
	var b := await _settled_draw()
	sleeve.material_override = old
	var aa := await _settled_draw()
	sleeve.material_override = live
	RenderingServer.render_loop_enabled = false
	paused = false
	if a.is_empty() or a != aa or a.size() != b.size() or sleeve.global_transform != anchor or camera.global_transform != eye:
		print("GSA_OTA_TRACK_CUFF_UNSTABLE ", JSON.stringify([tick, side, a.size(), aa.size(), b.size(),
			a == aa, sleeve.global_transform == anchor, camera.global_transform == eye]))
		return -1
	var count := 0
	var outside := 0
	var outside_bounds := Rect2i()
	var changed := Rect2i()
	var peak := 0
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var at := i * channels
		var delta := maxi(absi(a[at] - b[at]), maxi(absi(a[at + 1] - b[at + 1]), absi(a[at + 2] - b[at + 2])))
		if delta > 0:
			var xy := Vector2i(i % VIEW.x, i / VIEW.x)
			changed = Rect2i(xy, Vector2i.ONE) if changed == Rect2i() else changed.expand(xy)
			peak = maxi(peak, delta)
			if not crop.has_point(xy):
				outside += 1
				outside_bounds = Rect2i(xy, Vector2i.ONE) if outside_bounds == Rect2i() else outside_bounds.expand(xy)
		count += int(delta >= 12)
	print("GSA_OTA_TRACK_CUFF_RGB_SCOPE ", JSON.stringify([tick, side, str(crop), str(changed),
		count, peak, outside, str(outside_bounds)]))
	return count if outside == 0 else -1


func _settled_draw() -> PackedByteArray:
	await _draw()
	return await _draw()


func _draw() -> PackedByteArray:
	await process_frame
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	return shot.get_data() if shot != null and shot.get_size() == VIEW else PackedByteArray()


func _wrist(sleeve: MeshInstance3D, camera: Camera3D) -> Rect2:
	var surf := sleeve.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = surf[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = surf[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = surf[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = surf[Mesh.ARRAY_WEIGHTS]
	var rig := sleeve.get_node(sleeve.skeleton) as Skeleton3D
	var box := Rect2()
	for i in points.size():
		if uv[i].y < 0.89:
			continue
		var p := Vector3.ZERO
		for n in 4:
			var j := i * 4 + n
			if weights[j] <= 0.0001:
				continue
			var b := bones[j]
			p += (rig.get_bone_global_pose(sleeve.skin.get_bind_bone(b)) * sleeve.skin.get_bind_pose(b) * points[i]) * weights[j]
		var world := sleeve.to_global(p)
		if camera.is_position_behind(world):
			return Rect2()
		var screen := camera.unproject_position(world)
		box = Rect2(screen, Vector2.ONE) if box == Rect2() else box.expand(screen)
	return box
