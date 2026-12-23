extends "res://tests/street_cast_review.gd"
## Compare the surveyor's wider iris within unchanged fitted lid facets.
const Human = preload("res://street/street_human.gd")
const VIEW := Vector2i(960, 540)
const OLD_RADIUS := Vector2(0.0024, 0.00212)
const NEW_RADIUS := Vector2(0.0034, 0.00285)
const ROUTE := [[[KEY_S],55],[[],25],[[KEY_S,KEY_D],45],[[],30],[[KEY_A],30],[[],20],[[KEY_S],55],[[],30]]
var _scope_only := "--geometry-only" in OS.get_cmdline_user_args()
var _census := "--census-only" in OS.get_cmdline_user_args()

func _scope() -> bool:
	var rows := Human._read_eye_bank(Human.EYE_BANK_PATH)
	if rows.size() != 6:
		return false
	var owner := Human.new()
	var changes := 0
	var good := true
	for profile in rows:
		owner.face_id = int(profile[0])
		owner.skin = profile[1]
		for eye in profile[5]:
			for pose in eye[3]:
				var stock := owner._round_iris_sample_arrays(pose[0], eye[2], OLD_RADIUS)
				var live := owner._round_iris_sample_arrays(pose[0], eye[2])
				if var_to_bytes(live) != var_to_bytes(pose[1]):
					good = false
				if profile[0] == 0:
					if var_to_bytes(stock) == var_to_bytes(live):
						good = false
					for v: Vector3 in live[Mesh.ARRAY_VERTEX]:
						if absf(v.x-pose[0].x)>NEW_RADIUS.x+0.000002 or absf(v.y-pose[0].y)>NEW_RADIUS.y+0.000002:
							good = false
					changes += 1
				elif var_to_bytes(stock) != var_to_bytes(live):
					good = false
	owner.add_child(owner._body)
	owner.add_child(owner._leg_rig)
	owner.free()
	return good and changes == 10

func _run() -> void:
	if not _scope():
		return _fail("Surveyor iris scope or exact prepared-bank parity failed")
	print("GSA_OTA_SURVEYOR_IRIS_SCOPE_PASS 10")
	if _scope_only:
		quit()
		return
	root.size = VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Expected normal Street focus")
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var model: Node3D = walker._avatar
	var camera := root.get_camera_3d()
	var shell := model.find_child("FaceSkin", true, false) as MeshInstance3D
	if shell == null or model.face_id != 0:
		return _fail("Surveyor missing")
	var eyes: Array = model._irises
	if eyes.size() != 2:
		return _fail("Expected two fitted eye marks")
	var prepared: Array = Human._read_eye_bank(Human.EYE_BANK_PATH)[0][5]
	var found := {}
	var accepted := {}
	RenderingServer.render_loop_enabled = false
	var tick := 0
	for leg: Array in ROUTE:
		for key: Key in leg[0]:
			_key(key, true)
		for _i in range(leg[1]):
			await physics_frame
			tick += 1
			var feet: Vector3 = model.to_global(Vector3(0, 0.04, 0))
			var head: Vector3 = model.to_global(Vector3(0, 1.72, 0))
			var depth := shell.global_position.distance_to(camera.global_position)
			var incidence := (-shell.global_basis.z.normalized()).dot(shell.global_position.direction_to(camera.global_position))
			if depth < 2.8 or depth > 5.0 or incidence < 0.45 or not walker.is_on_floor() or not _avatar_readable(walker,camera,feet,head):
				continue
			if incidence < 0.80 and incidence >= 0.75:
				continue
			if not eyes[0].visible or not eyes[1].visible:
				continue
			var live: Array[ArrayMesh] = []
			var prior: Array[ArrayMesh] = []
			var rect := Rect2()
			var first := true
			for eye_index in 2:
				var eye: MeshInstance3D=eyes[eye_index]
				var actual := eye.mesh as ArrayMesh
				live.append(actual)
				var lid: MeshInstance3D=model.find_child("LeftLidContour" if eye_index==0 else "RightLidContour",true,false)
				var poses: Array = prepared[eye_index][3]
				var step_index: int=-1
				for k in poses.size():
					var shaped := ArrayMesh.new()
					shaped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,poses[k][1])
					if actual.surface_get_arrays(0) == shaped.surface_get_arrays(0):
						step_index=k
						break
				if step_index<0:
					return _fail("Live eye pose not found in prepared bank")
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,model._round_iris_sample_arrays(poses[step_index][0],lid.mesh.get_faces(),OLD_RADIUS))
				prior.append(mesh)
				for v: Vector3 in actual.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					var pixel := camera.unproject_position(eye.to_global(v))
					if first:
						rect=Rect2(pixel,Vector2.ZERO)
						first=false
					else:
						rect=rect.expand(pixel)
			var mode := "front" if incidence>=0.80 else "oblique"
			if rect.size.x<6.0 or rect.size.y<0.75 or not root.get_visible_rect().grow(-8).encloses(rect.grow(3)):
				continue
			var size := rect.get_area()
			if not found.has(mode) or size>found[mode][0]:
				if not _census and not accepted.has(mode) and _compare(eyes,prior,live,Rect2i(rect.grow(3)),mode,tick):
					accepted[mode]=true
				found[mode]=[size,tick,depth,incidence,str(rect)]
			if not _census and accepted.size()==2:
				break
		for key: Key in leg[0]:
			_key(key,false)
		if not _census and accepted.size()==2:
			break
	RenderingServer.render_loop_enabled=true
	print("GSA_OTA_SURVEYOR_IRIS_FRAMING ",JSON.stringify(found))
	unload_current_scene()
	for i in 4:
		await process_frame
	if (_census and found.size()!=2) or (not _census and accepted.size()!=2):
		return _fail("Need front and oblique normal walking camera views")
	print("GSA_OTA_SURVEYOR_IRIS_FRAMING_PASS 2" if _census else "GSA_OTA_SURVEYOR_IRIS_NATIVE_PASS 2")
	quit()

func _compare(eyes: Array, prior: Array[ArrayMesh], live: Array[ArrayMesh], crop: Rect2i, label: String, tick: int)->bool:
	for i in 2: eyes[i].mesh=prior[i]
	var a:=_pixels()
	for i in 2: eyes[i].mesh=live[i]
	var b:=_pixels()
	for i in 2: eyes[i].mesh=prior[i]
	var aa:=_pixels()
	for i in 2: eyes[i].mesh=live[i]
	if a.is_empty() or a.size()!=b.size() or a!=aa:
		return false
	var count:=0
	var outside:=0
	var channels:=a.size()/(VIEW.x*VIEW.y)
	for i in VIEW.x*VIEW.y:
		var off:=i*channels
		var delta:=maxi(absi(a[off]-b[off]),maxi(absi(a[off+1]-b[off+1]),absi(a[off+2]-b[off+2])))
		if delta>0 and not crop.has_point(Vector2i(i%VIEW.x,i/VIEW.x)):
			outside+=1
		if delta>=4: count+=1
	print("GSA_OTA_SURVEYOR_IRIS_RASTER ",JSON.stringify([tick,label,count,outside,str(crop)]))
	if outside>0 or count<2:
		return false
	var save_to:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not save_to.is_empty():
		var format:=Image.FORMAT_RGBA8 if channels==4 else Image.FORMAT_RGB8
		for pair in [["before",a],["after",b]]:
			var img:=Image.create_from_data(VIEW.x,VIEW.y,false,format,pair[1])
			if img.save_png(save_to.path_join("surveyor-iris-"+label+"-"+pair[0]+".png"))!=OK:
				return false
	return true

func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()



func _avatar_readable(walker: CharacterBody3D, camera: Camera3D, feet: Vector3, head: Vector3) -> bool:
	var view := root.get_visible_rect().grow(-15)
	for point: Vector3 in [feet,head]:
		if camera.is_position_behind(point) or not view.has_point(camera.unproject_position(point)):
			return false
	for point: Vector3 in [feet.lerp(head,0.24),feet.lerp(head,0.81)]:
		var sight := PhysicsRayQueryParameters3D.create(camera.global_position,point)
		sight.exclude = [walker.get_rid()]
		if not walker.get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
			return false
	return true
