extends "res://tests/drive_loop_smoke.gd"
const Art := preload("res://street/street_vehicle_art.gd")
const MOVE_MARKS := [Vector3(-17.8, 0.90, -1.0), Vector3(17.8, 0.90, 22.0), Vector3(-17.8,0.90,22.0)]
var _scope_only := "--geometry-only" in OS.get_cmdline_user_args()
var _census := "--census-only" in OS.get_cmdline_user_args()


const Builder = preload("res://street/street_vehicle_builder.gd")

const VIEW := Vector2i(960, 540)
var _witness := {"shade": false, "sun": false}
var _normal_exits:=0


func _run() -> void:
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	var stock: ArrayMesh
	var trial: ArrayMesh
	for variant: bool in [false, true]:
		var paint := Color("#a58a4d") if variant else Color("#667782")
		var key := [Art.Style.SEDAN, paint, variant]
		var builder:=Builder.new()
		builder.sedan_rub_profile=false
		var before: Array = builder._surface_arrays(Art.Style.SEDAN,paint,variant)
		var after: Array = Art.new()._surface_arrays(Art.Style.SEDAN, paint, variant)
		if not bank.has(key) or var_to_bytes(bank[key]) != var_to_bytes(after) or not _scope(before, after, variant):
			return _fail("Sedan side rub strip exceeded its scope or changed baked fleet data")
		if variant:
			var stock_node := Art._make_mesh_instance(before)
			var trial_node := Art._make_mesh_instance(after)
			stock = stock_node.mesh
			trial = trial_node.mesh
			stock_node.free()
			trial_node.free()
	for key in [[Art.Style.HATCHBACK,Color("#815c50"),false],[Art.Style.WAGON,Color("#826f58"),true],[Art.Style.DELIVERY,Color("#8a9986"),false]]:
		var legacy:=Builder.new()
		legacy.sedan_rub_profile=false
		assert(var_to_bytes(legacy._surface_arrays(key[0],key[1],key[2]))==var_to_bytes(Art.new()._surface_arrays(key[0],key[1],key[2])))
	assert(stock.get_aabb()==trial.get_aabb() and stock.get_surface_count()==1 and trial.get_surface_count()==1)
	print("GSA_OTA_SEDAN_RUB_PROFILE_SCOPE_PASS 2")
	if _scope_only:
		quit()
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("The moving sedan comparison needs a renderer")
	for mark: Vector3 in MOVE_MARKS:
		await _capture(mark, stock, trial)
		if current_scene!=null and current_scene.scene_file_path=="res://street/street.tscn":
			RenderingServer.render_loop_enabled=true
			_key(KEY_ESCAPE,true);await scene_changed;_key(KEY_ESCAPE,false)
			if current_scene.scene_file_path!="res://Title.tscn":return _fail("Normal title exit missing")
			_normal_exits+=1
		if _witness.sun and _witness.shade:
			break
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not (_witness.sun and _witness.shade):
		return _fail("No accepted sun/shade pair from ordinary walking camera")
	if _normal_exits<1:return _fail("No normal title exit")
	print("GSA_OTA_SEDAN_RUB_PROFILE_NORMAL_EXIT_PASS")
	print("GSA_OTA_SEDAN_RUB_PROFILE_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_RUB_PROFILE_NATIVE_PASS 2")
	quit()


func _capture(mark: Vector3, stock: ArrayMesh, trial: ArrayMesh) -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Title lost keyboard focus")
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var actor: CharacterBody3D = current_scene.get_node("Walker")
	var sedan: CharacterBody3D = current_scene.get_node("TrafficEast")
	var shell: MeshInstance3D = sedan.get_node("TrafficSedan")
	var live: ArrayMesh = shell.mesh
	if live.get_aabb() != trial.get_aabb() or live.get_faces() != trial.get_faces() \
			or var_to_bytes(live.surface_get_arrays(0)) != var_to_bytes(trial.surface_get_arrays(0)):
		_fail("Candidate differs from the live sedan silhouette bounds")
		return
	var ball := root.get_camera_3d()
	var sunlight := Vector3.ZERO
	for child in current_scene.get_children():
		if child is DirectionalLight3D and child.shadow_enabled:
			sunlight = child.global_basis.z
			break
	if sunlight == Vector3.ZERO:
		_fail("No main street sun")
		return
	if not await _walk_to(actor,mark):
		print("RUB_ROUTE_BLOCKED ",actor.global_position," target ",mark)
		return
	RenderingServer.render_loop_enabled = false
	_key(KEY_W, true)
	for tick in 12:
		await physics_frame
	_key(KEY_W, false)
	for tick in range(2700):
		await physics_frame
		var sign_x := signf(sedan.to_local(ball.global_position).x)
		var center := sedan.to_global(_posed_body(Vector3(sign_x * 0.892, .118, 0.0), shell))
		var distance := center.distance_to(ball.global_position)
		var outward := sedan.global_basis.x * sign_x
		if distance < 4.5 or distance > 14.5 or outward.dot(center.direction_to(ball.global_position)) < 0.32:
			continue
		var crop := Rect2()
		var first := true
		var fully_in_front := true
		for z: float in [-.81, .83]:
			for h: float in [.081, .150]:
				var x := .899
				var world := sedan.to_global(_posed_body(Vector3(sign_x * x, h, z), shell))
				if ball.is_position_behind(world):
					fully_in_front = false
					continue
				var px := ball.unproject_position(world)
				crop = Rect2(px, Vector2.ONE) if first else crop.expand(px)
				first = false
		if first or not fully_in_front or crop.size.x < 12 or crop.size.y < 2 or not Rect2(Vector2.ZERO, VIEW).grow(-25).encloses(crop):
			continue
		if not _visible(center + outward * 0.005, ball.global_position, sedan, actor):
			continue
		var lit := outward.dot(sunlight) > 0.16 and _visible(center + outward * 0.012, center + sunlight * 50.0, sedan, actor)
		var group := "sun" if lit else "shade"
		if _witness[group]:
			continue
		var local := Rect2i(crop.grow(8))
		print("GSA_OTA_SEDAN_RUB_PROFILE_FRAMING ", JSON.stringify([group, tick, str(mark), roundf(distance * 100) / 100,
			roundf(outward.dot(sunlight) * 100) / 100, str(local)]))
		if _census:
			_witness[group] = true
			continue
		# All three draws observe one fixed frame of the real moving route,
		# with the active lamps, shader, wheels and camera state preserved.
		shell.mesh = stock
		var a := _pixels()
		shell.mesh = trial
		var b := _pixels()
		shell.mesh = stock
		var aa := _pixels()
		shell.mesh = live
		if a.is_empty() or b.size() != a.size() or a != aa:
			_fail("Stock A/A in the live route was not exact")
			return
		var evidence := _scan(a, b, local)
		print("GSA_OTA_SEDAN_RUB_PROFILE_PIXELS ", JSON.stringify([group, evidence.x, evidence.y, evidence.z]))
		# The side moulding must read at gameplay scale.
		if evidence.x >= 8 and evidence.y == 0 and evidence.z >= 10:
			_witness[group] = true
			var output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
			if not output.is_empty():
				var format := Image.FORMAT_RGBA8 if a.size()==VIEW.x*VIEW.y*4 else Image.FORMAT_RGB8
				for pair in [["before",a],["after",b]]:
					var img:=Image.create_from_data(VIEW.x,VIEW.y,false,format,pair[1])
					assert(img.save_png(output.path_join("sedan-rub-profile-"+group+"-"+pair[0]+".png"))==OK)
		if _witness.sun and _witness.shade:
			break


func _walk_to(actor:CharacterBody3D,mark:Vector3)->bool:
	# Reach the original street sightlines from the player's actual spawn.
	for axis in [0,2]:
		var positive:=KEY_D if axis==0 else KEY_S
		var negative:=KEY_A if axis==0 else KEY_W
		var requested:Key=positive if mark[axis]>actor.global_position[axis] else negative
		_key(requested,true)
		for frame in 1000:
			await physics_frame
			if absf(actor.global_position[axis]-mark[axis])<.2:break
		_key(requested,false)
		if absf(actor.global_position[axis]-mark[axis])>.4:return false
	return true

func _triangles(rows:Array)->Dictionary:
	var result:={}
	var ids:PackedInt32Array=rows[Mesh.ARRAY_INDEX]
	for i in range(0,ids.size(),3):
		var corners:=[]
		for j in range(i,i+3):
			var v:=ids[j]
			corners.append([rows[Mesh.ARRAY_VERTEX][v],rows[Mesh.ARRAY_NORMAL][v],
				rows[Mesh.ARRAY_COLOR][v],rows[Mesh.ARRAY_TEX_UV][v],rows[Mesh.ARRAY_TEX_UV2][v]])
		var key:=var_to_bytes(corners).hex_encode()
		result[key]=result.get(key,0)+1
	return result

func _scope(old:Array, new:Array, _taxi:bool)->bool:
	var before:=_triangles(old)
	var after:=_triangles(new)
	var removed:=0
	var inserted:=0
	for pair in [[before,after],[after,before]]:
		for key:String in pair[0]:
			var count:int=pair[0][key]-pair[1].get(key,0)
			if count<=0:continue
			for row in bytes_to_var(key.hex_decode()):
				var p:Vector3=row[0]
				if absf(p.x)<.88 or absf(p.x)>.899 or p.y<.0809 or p.y>.1501 or p.z<-.8101 or p.z>.8301:
					print("OUTSIDE ",p," ",row);return false
				if row[1].x*signf(p.x)<.65 or row[2].a!=1.0 or row[3]!=Art.Glass.SOLID_UV or row[4]!=Art.SHELL_TAG:
					print("ATTR ",row);return false
			if pair[0]==before:removed+=count
			else:inserted+=count
	print("SEDAN_RUB_PROFILE_SCOPE ",removed," ",inserted)
	return removed==4 and inserted==12

func _posed_body(point: Vector3, shell: MeshInstance3D) -> Vector3:
	# Match sprung-shell roll then pitch before projecting its proposed crop.
	# The collision transform by itself does not contain those visual tilts.
	var roll: Variant = shell.get_instance_shader_parameter(&"chassis_lean_basis")
	var pitch: Variant = shell.get_instance_shader_parameter(&"chassis_pitch_basis")
	if roll is Vector2:
		var from_roll := Vector2(point.x, point.y + 0.22)
		point.x = from_roll.x * roll.x - from_roll.y * roll.y
		point.y = from_roll.x * roll.y + from_roll.y * roll.x - 0.22
	if pitch is Vector2:
		var from_pitch := Vector2(point.y + 0.22, point.z)
		point.y = from_pitch.x * pitch.x - from_pitch.y * pitch.y - 0.22
		point.z = from_pitch.x * pitch.y + from_pitch.y * pitch.x
	return point


func _visible(from: Vector3, to: Vector3, sedan: CharacterBody3D, actor: CharacterBody3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [sedan.get_rid(), actor.get_rid()]
	return sedan.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var image := root.get_texture().get_image()
	return image.get_data() if image != null and image.get_size() == VIEW else PackedByteArray()


func _scan(a: PackedByteArray, b: PackedByteArray, local: Rect2i) -> Vector3i:
	var result := Vector3i.ZERO
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var at := i * channels
		var delta := maxi(absi(a[at] - b[at]), maxi(absi(a[at + 1] - b[at + 1]), absi(a[at + 2] - b[at + 2])))
		if delta == 0:
			continue
		var inside := local.has_point(Vector2i(i % VIEW.x, i / VIEW.x))
		result.x += int(inside)
		result.y += int(not inside)
		if inside:
			result.z = maxi(result.z, delta)
	return result
