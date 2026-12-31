extends "res://tests/street_cast_review.gd"
## Natural asymmetric hairline on the ordinary ponytail resident.
## Preserve the original crown, nape, tail movement and triangle budget.
const VIEW := Vector2i(960, 540)
const ROUTE := [[KEY_D, 584], [KEY_W, 147], [0, 3600]]
const Human = preload("res://street/street_human.gd")
const Bank = preload("res://street/street_headwear_bank.gd")
const Face = preload("res://street/street_face.gd")
var _census := "--census-only" in OS.get_cmdline_user_args()
var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")


func _run() -> void:
	root.size = VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Expected ordinary Street focus")
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var resident := current_scene.get_node("Pedestrians").get_child(4) as Node3D
	var model := resident.get_node("StreetHuman")
	var cap := model.find_child("HairShell", true, false) as MeshInstance3D
	var camera := root.get_camera_3d()
	if cap == null or model.face_id != 5 or model.outfit_id != "quilted vest":
		return _fail("Expected ordinary ponytail resident")
	var rings: Array[Vector4] = [Vector4(.087,.084,.092,.004),Vector4(.166,.087,.093,.008),
		Vector4(.215,.058,.071,.013),Vector4(.232,.006,.009,.014)]
	var old := ArrayMesh.new()
	old.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, model._hair_shell_arrays(rings,4,14,PackedVector3Array(),false))
	var fresh := ArrayMesh.new()
	fresh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, model._hair_shell_arrays(rings,4,14,PackedVector3Array()))
	var live := cap.mesh as ArrayMesh
	if old.get_faces().size() != 378 or fresh.get_faces().size() != 378 or live.get_surface_count() != 1 \
			or var_to_bytes(fresh.surface_get_arrays(0)) != var_to_bytes(live.surface_get_arrays(0)) \
			or old.get_faces() == fresh.get_faces():
		return _fail("Hairline triangle budget or actual baked shell changed")
	if Bank.producer_fingerprint(Human, Face) != Bank.PRODUCER:
		return _fail("Expected exact source-bound headwear bank")
	var shape:Vector4=Human.HEADS[5]
	var scalp:=Face.mesh(shape.z,shape.w,5,model.skin).get_faces()
	var moved:=0
	var low:=INF
	var high:=-INF
	for row:int in 4:
		for i:int in 14:
			var theta:=TAU*i/14.
			var a:Vector3=model._hair_vertex(rings[row],theta,row,4,false)
			var b:Vector3=model._hair_vertex(rings[row],theta,row,4,true)
			if a==b:continue
			if row!=0 or sin(theta)>=0 or b.distance_to(a)>.015 or gap(b,scalp)<.004:
				return _fail("Sweep altered crown/nape or crossed the fitted scalp")
			moved+=1
			low=minf(low,b.y-a.y);high=maxf(high,b.y-a.y)
	if moved!=6 or low>-.010 or high<.006:return _fail("Asymmetric hairline absent")
	print("GSA_OTA_PONY_HAIRLINE_SCOPE_PASS 126 6")
	var sun := Vector3.ZERO
	for node in current_scene.get_children():
		if node is DirectionalLight3D and node.shadow_enabled:
			sun = node.global_basis.z
			break
	if sun.y < 0.05:
		return _fail("Expected real sunlight")
	var hits := {}
	var tick := 0
	RenderingServer.render_loop_enabled = false
	for leg: Array in ROUTE:
		if leg[0] != 0:
			_key(leg[0], true)
		for i in leg[1]:
			await physics_frame
			tick += 1
			var feet: Vector3 = model.to_global(Vector3(0, 0.04, 0))
			var head: Vector3 = model.to_global(Vector3(0, 1.72, 0))
			var center := cap.to_global(live.get_aabb().get_center())
			var depth := -(camera.global_transform.affine_inverse() * feet).z
			var incidence := (-resident.global_basis.z).dot(feet.direction_to(camera.global_position))
			if depth < 2.0 or depth > 5.0 or incidence < 0.4 or not walker.is_on_floor() \
					or not _readable(walker, camera, feet, head, depth):
				continue
			if incidence >= 0.73 and incidence < 0.80:
				continue
			var mode := "front" if incidence >= 0.80 else "oblique"
			if hits.has(mode):
				continue
			var target := Rect2()
			var shadow := Rect2()
			for corner in 8:
				var p := cap.to_global(live.get_aabb().merge(old.get_aabb()).get_endpoint(corner))
				var uv := camera.unproject_position(p)
				target = Rect2(uv, Vector2.ONE) if target == Rect2() else target.expand(uv)
				for ground in [feet.y, feet.y + 0.95, feet.y + 1.5]:
					var cast := p - sun * maxf(0.0, (p.y - ground) / sun.y)
					if camera.is_position_behind(cast):
						continue
					var s := camera.unproject_position(cast)
					shadow = Rect2(s, Vector2.ONE) if shadow == Rect2() else shadow.expand(s)
			if target.size.x < 22 or target.size.y < 10 or not root.get_visible_rect().grow(-8).encloses(target):
				continue
			if _census:
				print("GSA_OTA_PONY_HAIRLINE_FRAME ", JSON.stringify([tick,mode,depth,str(target)]))
				hits[mode] = true
			elif _compare(cap, old, live, Rect2i(target.grow(5)), Rect2i(shadow.grow(7)), mode, tick, depth):
				hits[mode] = true
			if hits.size() == 2:
				break
		if leg[0] != 0:
			_key(leg[0], false)
		if hits.size() == 2:
			break
	RenderingServer.render_loop_enabled = true
	if hits.size() != 2:
		return _fail("Need front and oblique ponytail hairline witnesses")
	var id := current_scene.get_instance_id()
	_key(KEY_ESCAPE,true)
	await scene_changed
	_key(KEY_ESCAPE,false)
	if current_scene.scene_file_path != "res://Title.tscn":
		return _fail("Normal title return missing")
	if not _census:
		await RenderingServer.frame_post_draw
		var settle := Time.get_ticks_msec() + 300
		while Time.get_ticks_msec() < settle:
			await process_frame
	for i in 4:
		await process_frame
	if is_instance_id_valid(id):
		return _fail("Street failed to retire")
	print("GSA_OTA_PONY_HAIRLINE_FRAMING_PASS 2" if _census else "GSA_OTA_PONY_HAIRLINE_NATIVE_PASS 2")
	quit.call_deferred()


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
	if strong < 12 or peak < 10 or outside != 0:
		return false
	print("GSA_OTA_PONY_HAIRLINE_RGB ", JSON.stringify([tick,mode,depth,strong,peak,outside]))
	return not _out.is_empty() and a.save_png(_out.path_join("pony-hairline-"+mode+"-before.png")) == OK \
		and b.save_png(_out.path_join("pony-hairline-"+mode+"-after.png")) == OK

func gap(p:Vector3,scalp:PackedVector3Array)->float:
	var out:=Vector3(p.x,0,p.z).normalized()
	var origin:=Vector3(0,p.y,0)+out*.2
	var closest:=INF
	for i in range(0,scalp.size(),3):
		var hit:Variant=Geometry3D.ray_intersects_triangle(origin,-out,scalp[i],scalp[i+1],scalp[i+2])
		if hit is Vector3:closest=minf(closest,origin.distance_to(hit))
	return closest-origin.distance_to(p)
