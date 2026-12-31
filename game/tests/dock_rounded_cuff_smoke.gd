extends "res://tests/street_cast_review.gd"
## Keep the same 216-triangle closed shell; move angular resolution to
## the wide knit cuff instead of spending it on the very small crown tip.
const VIEW := Vector2i(960, 540)
const FRONT_ROUTE := [[KEY_D, 59], [KEY_W, 241], [0, 96], [KEY_A, 143], [KEY_W, 274], [0, 1024]]
const OBLIQUE_ROUTE := [[KEY_D, 59], [KEY_W, 241], [0, 96], [KEY_A, 128], [KEY_W, 274], [0, 1024]]
const Human = preload("res://street/street_human.gd")
const Bank = preload("res://street/street_headwear_bank.gd")
const Face = preload("res://street/street_face.gd")
var _census := "--census-only" in OS.get_cmdline_user_args()
var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _best_strength := -1


func _run() -> void:
	root.size = VIEW
	for desired: String in ["front", "oblique"]:
		_best_strength = -1
		if not await _visit(desired, FRONT_ROUTE if desired == "front" else OBLIQUE_ROUTE):
			return _fail("Need shaded ordinary " + desired + " cap witness")
	print("GSA_OTA_DOCK_ROUNDED_CUFF_FRAMING_PASS 2" if _census else "GSA_OTA_DOCK_ROUNDED_CUFF_NATIVE_PASS 2")
	quit.call_deferred()


func _abort(why: String) -> bool:
	push_error(why)
	return false


func _visit(desired: String, route: Array) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _abort("Expected ordinary Street focus")
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var resident := current_scene.get_node("Pedestrians").get_child(2) as Node3D
	var model := resident.get_node("StreetHuman")
	var cap := model.find_child("FoldedKnitCap", true, false) as MeshInstance3D
	var camera := root.get_camera_3d()
	if cap == null or model.face_id != 3 or model.outfit_id != "dock worker":
		return _abort("Expected ordinary dock worker")
	var old := ArrayMesh.new()
	old.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, model._dock_knit_arrays(true, false))
	var fresh := ArrayMesh.new()
	fresh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, model._dock_knit_arrays())
	var live := cap.mesh as ArrayMesh
	if old.get_faces().size() != 648 or fresh.get_faces().size() != 648 or live.get_surface_count() != 1 \
			or var_to_bytes(fresh.surface_get_arrays(0)) != var_to_bytes(live.surface_get_arrays(0)) \
			or old.get_faces() == fresh.get_faces() or old.get_aabb() != fresh.get_aabb():
		return _abort("Cuff changed triangle budget, envelope, or original live cap")
	if Bank.producer_fingerprint(Human, Face) != Bank.PRODUCER:
		return _abort("Expected exact source-bound headwear bank")
	if desired == "front":
		print("GSA_OTA_DOCK_ROUNDED_CUFF_SCOPE_PASS 216")
	var sun := Vector3.ZERO
	for node in current_scene.get_children():
		if node is DirectionalLight3D and node.shadow_enabled:
			sun = node.global_basis.z
			break
	if sun.y < 0.05:
		return _abort("Expected real sunlight")
	var hits := {}
	var tick := 0
	RenderingServer.render_loop_enabled = false
	for leg: Array in route:
		if leg[0] != 0:
			_key(leg[0], true)
		for i in leg[1]:
			await physics_frame
			tick += 1
			var feet: Vector3 = model.to_global(Vector3(0, 0.04, 0))
			var head: Vector3 = model.to_global(Vector3(0, 1.72, 0))
			var center := cap.to_global(live.get_aabb().get_center())
			var depth := -(camera.global_transform.affine_inverse() * feet).z
			# The cap is attached to the head, not the pedestrian's foot
			# frame; use the actual target orientation for a true head view.
			var incidence := (-cap.global_basis.z.normalized()).dot(center.direction_to(camera.global_position))
			if depth < 2.95 or depth > 4.2 or incidence < 0.4 or not walker.is_on_floor() \
					or not _readable(walker, camera, feet, head, depth):
				continue
			var ray := PhysicsRayQueryParameters3D.create(center, center + sun * 45.0)
			ray.exclude = [walker.get_rid()]
			# The dock worker's actual west sidewalk is shaded over
			# the tested route. Keep two ordinary facing angles
			# rather than manufacturing a sunlit actor.
			if resident.get_world_3d().direct_space_state.intersect_ray(ray).is_empty() or (incidence >= 0.73 and incidence < 0.80):
				continue
			var mode := "front" if incidence >= 0.80 else "oblique"
			if mode != desired or hits.has(mode):
				continue
			var target := Rect2()
			var shadow := Rect2()
			for corner in 8:
				var p := cap.to_global(live.get_aabb().get_endpoint(corner))
				var uv := camera.unproject_position(p)
				target = Rect2(uv, Vector2.ONE) if target == Rect2() else target.expand(uv)
				for ground in [feet.y, feet.y + 0.95, feet.y + 1.5]:
					var cast := p - sun * maxf(0.0, (p.y - ground) / sun.y)
					if camera.is_position_behind(cast):
						continue
					var s := camera.unproject_position(cast)
					shadow = Rect2(s, Vector2.ONE) if shadow == Rect2() else shadow.expand(s)
			if target.size.x < 35 or target.size.y < 16 or not root.get_visible_rect().grow(-8).encloses(target):
				continue
			if _census:
				print("GSA_OTA_DOCK_ROUNDED_CUFF_FRAME ", JSON.stringify([tick,mode,depth,str(target)]))
				hits[mode] = true
			elif _compare(cap, old, live, Rect2i(target.grow(5)), Rect2i(shadow.grow(7)), mode, tick, depth):
				hits[mode] = true
			if hits.size() == 1:
				break
		if leg[0] != 0:
			_key(leg[0], false)
		if hits.size() == 1:
			break
	RenderingServer.render_loop_enabled = true
	if hits.size() != 1:
		return _abort("Need the targeted shaded cap witness")
	var id := current_scene.get_instance_id()
	_key(KEY_ESCAPE,true)
	await scene_changed
	_key(KEY_ESCAPE,false)
	if current_scene.scene_file_path != "res://Title.tscn":
		return _abort("Normal title return missing")
	if not _census:
		await RenderingServer.frame_post_draw
		var settle := Time.get_ticks_msec() + 300
		while Time.get_ticks_msec() < settle:
			await process_frame
	for i in 4:
		await process_frame
	if is_instance_id_valid(id):
		return _abort("Street failed to retire")
	return true


func _pixels() -> Image:
	RenderingServer.force_draw(true,0.0)
	return root.get_texture().get_image()


func _compare(cap: MeshInstance3D, old: ArrayMesh, fresh: ArrayMesh, target: Rect2i,
		shadow: Rect2i, mode: String, tick: int, depth: float) -> bool:
	cap.mesh = old
	var a := _pixels()
	cap.mesh = fresh
	var b := _pixels()
	cap.mesh = old
	var again := _pixels()
	cap.mesh = fresh
	if a == null or b == null or again == null or a.get_size() != VIEW or a.get_data() != again.get_data():
		return false
	var before := a.get_data()
	var after := b.get_data()
	if before.size() != after.size():
		return false
	var stride := before.size() / (VIEW.x * VIEW.y)
	var strong := 0
	var outside := 0
	var peak := 0
	for i in VIEW.x * VIEW.y:
		var k := i * stride
		var delta := maxi(absi(before[k]-after[k]),maxi(absi(before[k+1]-after[k+1]),absi(before[k+2]-after[k+2])))
		if delta == 0:
			continue
		var p := Vector2i(i % VIEW.x, i / VIEW.x)
		if target.has_point(p):
			strong += int(delta >= 4)
			peak = maxi(peak,delta)
		elif not shadow.has_point(p):
			outside += 1
	if outside == 0 and strong > _best_strength:
		_best_strength = strong
		print("GSA_OTA_DOCK_ROUNDED_CUFF_WITNESS ", JSON.stringify([tick,mode,depth,strong,peak,outside]))
	if strong < 12 or peak < 8 or outside != 0:
		return false
	print("GSA_OTA_DOCK_ROUNDED_CUFF_RGB ", JSON.stringify([tick,mode,depth,strong,peak,outside]))
	return not _out.is_empty() and a.save_png(_out.path_join("dock-rounded-cuff-"+mode+"-before.png")) == OK \
		and b.save_png(_out.path_join("dock-rounded-cuff-"+mode+"-after.png")) == OK
