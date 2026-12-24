extends SceneTree
const Human = preload("res://street/street_human.gd")
const SIZE := Vector2i(960,540)
var framing_only := "--framing-only" in OS.get_cmdline_user_args()
const ROUTE := [[KEY_D,82],[KEY_W,408],[KEY_S,396],[KEY_D,432],[KEY_W,476]]
func _initialize():
	run.call_deferred()
func key(code:int,pressed:bool):
	var e:=InputEventKey.new()
	e.keycode=code;e.physical_keycode=code;e.pressed=pressed;Input.parse_input_event(e);Input.flush_buffered_events()
func run():
	if not scope():
		push_error("Six original neck profiles lost color taper, skin binding or fixed geometry bounds.")
		quit(1)
		return
	print("GSA_OTA_NECK_ART_CAST_SCOPE_PASS 6 864")
	root.size=SIZE
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	assert(current_scene.get_node("Center/Content/Street").has_focus())
	key(KEY_ENTER,true);await process_frame;key(KEY_ENTER,false)
	await scene_changed
	var walker:=current_scene.get_node("Walker") as CharacterBody3D
	var model=walker._avatar
	var neck:=model.find_child("StreetNeck",true,false) as MeshInstance3D
	assert(neck!=null)
	var live := neck.material_override as StandardMaterial3D
	assert(live.vertex_color_use_as_albedo and neck.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR].size() == 144)
	var stock := live.duplicate() as StandardMaterial3D
	stock.vertex_color_use_as_albedo = false
	print("GSA_OTA_NECK_ART_SCOPE_PASS 144")
	RenderingServer.render_loop_enabled = false
	var cam:=root.get_camera_3d()
	var sun:=Vector3.ZERO
	for node in current_scene.get_children():
		if node is DirectionalLight3D and node.shadow_enabled:
			sun=node.global_basis.z;break
	assert(sun!=Vector3.ZERO)
	var hits:Dictionary={}
	var tick:=0
	for segment in ROUTE:
		key(segment[0],true)
		for _frame in segment[1]:
			await physics_frame
			tick+=1
			if tick%9!=0 or not walker.is_on_floor():continue
			var back:Vector3=model._body.global_basis.z.normalized()
			var at:Vector3=model._body.to_global(Vector3(0,1.54,.06))
			var depth:=-(cam.global_transform.affine_inverse()*at).z
			if depth<3 or depth>7 or back.dot(at.direction_to(cam.global_position))<.6 or sun.dot(back)<.16:continue
			var query:=PhysicsRayQueryParameters3D.create(at,at+sun*42);query.exclude=[walker.get_rid()]
			var label:="sun" if walker.get_world_3d().direct_space_state.intersect_ray(query).is_empty() else "shade"
			if hits.has(label):continue
			var rect:=Rect2()
			for corner in 8:
				var px:=cam.unproject_position(neck.to_global(neck.custom_aabb.get_endpoint(corner)))
				rect=Rect2(px,Vector2.ONE) if rect==Rect2() else rect.expand(px)
			if rect.size.x<8 or rect.size.y<12 or not root.get_visible_rect().grow(-8).encloses(rect):continue
			if not framing_only and not compare(neck, stock, live, Rect2i(rect.grow(3)), label, tick):
				continue
			hits[label]=true
			print("GSA_OTA_NECK_ART_VIEW ",label," ",tick," ",depth," ",rect)
			if hits.size()==2:break
		key(segment[0],false)
		if hits.size()==2:break
	assert(hits.size()==2)
	var street_id := current_scene.get_instance_id()
	RenderingServer.render_loop_enabled = true
	key(KEY_ESCAPE,true)
	await scene_changed
	key(KEY_ESCAPE,false)
	assert(current_scene.scene_file_path == "res://Title.tscn")
	if not framing_only:
		await RenderingServer.frame_post_draw
		var quiet_until := Time.get_ticks_msec() + 300
		while Time.get_ticks_msec() < quiet_until: await process_frame
	for i in 4:await process_frame
	assert(not is_instance_id_valid(street_id))
	stock = null
	live = null
	print("GSA_OTA_NECK_ART_FRAMING_PASS 2" if framing_only else "GSA_OTA_NECK_ART_NATIVE_PASS 2")
	quit.call_deferred()

func scope() -> bool:
	var vertices := 0
	for i in 6:
		var model := Human.new()
		model.surveyor = i == 0
		model.variant = 0 if i == 0 else i - 1
		model.player_jog_hands = i == 0
		root.add_child(model)
		var neck := model.find_child("StreetNeck", true, false) as MeshInstance3D
		if neck == null:
			model.free()
			return false
		var mat := neck.material_override as StandardMaterial3D
		# The existing plain forearm meshes are white (or have no color attribute).
		# Dock gloves already use their own colored material; leave them separate.
		for arm: MeshInstance3D in model.find_children("ForearmAndHand", "MeshInstance3D", true, false):
			if arm.material_override != mat:
				continue
			var arm_colors: Variant = arm.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			if arm_colors != null:
				for color: Color in arm_colors:
					if color != Color.WHITE:
						model.free()
						return false
		var arr := neck.mesh.surface_get_arrays(0)
		var colors: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var points: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		if not mat.vertex_color_use_as_albedo or colors.size() != 144 or points.size() != 144 or weights.size() != 576:
			model.free()
			return false
		var joins := 0
		var minimum := 1.0
		for j in colors.size():
			var col := colors[j]
			if col.r <= 0.75 or col.r > 1.0 or col.r != col.g or col.g != col.b or col.a != 1.0:
				model.free()
				return false
			minimum = minf(minimum, col.r)
			if weights[j * 4 + 1] == 1.0:
				if col != Color.WHITE:
					model.free()
					return false
				joins += 1
		if joins != 24 or minimum > 0.83:
			model.free()
			return false
		vertices += colors.size()
		model.free()
	return vertices == 864


func pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var frame := root.get_texture().get_image()
	return frame.get_data() if frame != null and frame.get_size() == SIZE else PackedByteArray()

func compare(neck: MeshInstance3D, stock: StandardMaterial3D, live: StandardMaterial3D, crop: Rect2i, label: String, tick: int) -> bool:
	neck.material_override = stock
	var a := pixels()
	neck.material_override = live
	var b := pixels()
	neck.material_override = stock
	var aa := pixels()
	neck.material_override = live
	if a.is_empty() or a.size() != b.size() or a != aa:
		return false
	var channels := a.size() / (SIZE.x * SIZE.y)
	var count := 0
	var outside := 0
	var maximum := 0
	for i in SIZE.x * SIZE.y:
		var off := i * channels
		var delta := maxi(absi(a[off] - b[off]), maxi(absi(a[off + 1] - b[off + 1]), absi(a[off + 2] - b[off + 2])))
		if delta > 0 and not crop.has_point(Vector2i(i % SIZE.x, i / SIZE.x)):
			outside += 1
		if delta >= 3: count += 1
		maximum = maxi(maximum, delta)
	print("GSA_OTA_NECK_ART_COMPARE ",label," ",tick," ",count," ",outside," ",maximum)
	if outside != 0 or count < 8 or maximum < 6:
		return false
	var save_to := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not save_to.is_empty():
		var format := Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8
		for pair in [["before", a], ["after", b]]:
			var frame := Image.create_from_data(SIZE.x, SIZE.y, false, format, pair[1])
			if frame.save_png(save_to.path_join("neck-definition-" + label + "-" + pair[0] + ".png")) != OK:
				return false
	return true
