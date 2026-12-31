extends "res://tests/drive_loop_smoke.gd"
const Glass := preload("res://street/street_traffic_glass.gd")
const MOVE_MARKS := [Vector3(-17.8, 0.90, -1.0), Vector3(17.8, 0.90, 22.0)]
const VIEW := Vector2i(960, 540)
const OLD_SHARED := "b5ffab1b893fdd7a84a50202f7d3ee70cf4e3972fbc47618a5a0b8fce27ce9d7"
const OTHER := ["38ab247895720bac9cf1942e8e0e39457cca5486929c1a7dfa2a54bee467fde0",
	"18979af715f65468665ded10984fd48975084ca37021f9c300b1b30cc4c0d252",
	"bdf432d01708cc9428421a1c835cf9dd0fea35a74a00c6f96a1b140ab9caaf20"]
var _scope_only := "--geometry-only" in OS.get_cmdline_user_args()
var _census := "--census-only" in OS.get_cmdline_user_args()
var _witness := {"shade": false, "sun": false}


func _sha(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()


func _run() -> void:
	var stock := Glass._with_sedan_sill(Glass._legacy_moving_image())
	var trial := Glass._with_sedan_grips(stock)
	var live := Glass.atlas().get_image()
	if _sha(stock.get_data()) != OLD_SHARED or live.get_data() != trial.get_data():
		return _fail("Exact stock/candidate atlas bytes not loaded")
	var a := stock.get_data()
	var b := trial.get_data()
	var changed := 0
	for level in stock.get_mipmap_count()+1:
		var size := 128>>level
		var base := stock.get_mipmap_offset(level)
		for y in size:
			for x in size:
				var at := base+(y*size+x)*3
				if a.slice(at,at+3)==b.slice(at,at+3): continue
				var pixel := Vector2i(x,y)*(1<<level)
				if level>=3 or not (Rect2i(88,100,12,8).has_point(pixel) or Rect2i(112,100,12,8).has_point(pixel)):
					return _fail("Sedan door-grip art escaped authored fine mips")
				changed += 1
	if changed!=84:
		return _fail("Exact grip atlas change count changed")
	for x: int in [94,117]:
		var top := live.get_pixel(x,104).r
		var pocket := live.get_pixel(x,105).r
		if top>0.72 or top-pocket<0.08 or live.get_pixel(x,109).r<0.97:
			return _fail("Grip needs a narrow brighter lip above a dark pocket")
	var textures := [Glass.empty_cabin_atlas(), Glass.parked_panelvan_atlas(), Glass.front_cabin()]
	for i in textures.size():
		if _sha(textures[i].get_image().get_data()) != OTHER[i]:
			return _fail("Parked or cabin atlas changed")
	# The mirror changes only the dedicated moving cabin, while the
	# original unmirrored cabin digest remains an independent witness.
	if _sha(Glass._atlas_painter().front_cabin_image(false).get_data()) != "9e45d90e5ccd4e8a8e0a6df46de34bfa2187f0689c80abc4725868caad9d31cf":
		return _fail("Unmirrored cabin reference changed")
	print("GSA_OTA_SEDAN_GRIP_SCOPE_PASS 84")
	if _scope_only:
		quit()
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("The grip comparison needs a renderer")
	var old_texture := ImageTexture.create_from_image(stock)
	for mark: Vector3 in MOVE_MARKS:
		await _capture(mark,old_texture)
		if _witness.sun and _witness.shade: break
	RenderingServer.render_loop_enabled=true
	unload_current_scene()
	for i in 4: await process_frame
	if not (_witness.sun and _witness.shade):
		return _fail("No accepted sun/shade pair from ordinary walking camera")
	print("GSA_OTA_SEDAN_GRIP_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_GRIP_NATIVE_PASS 2")
	quit()


func _capture(mark: Vector3, old_texture: ImageTexture) -> void:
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
	var live := shell.material_override as ShaderMaterial
	if live==null or live.get_shader_parameter("albedo_atlas")!=Glass.atlas():
		return _fail("Expected exact live traffic paint")
	var stock := live.duplicate() as ShaderMaterial
	stock.set_shader_parameter("albedo_atlas",old_texture)
	var ball := root.get_camera_3d()
	var sunlight := Vector3.ZERO
	for child in current_scene.get_children():
		if child is DirectionalLight3D and child.shadow_enabled:
			sunlight = child.global_basis.z
			break
	if sunlight == Vector3.ZERO:
		_fail("No main street sun")
		return
	actor.global_position = mark
	RenderingServer.render_loop_enabled = false
	_key(KEY_W, true)
	for tick in 12:
		await physics_frame
	_key(KEY_W, false)
	for tick in range(2700):
		await physics_frame
		var sign_x := signf(sedan.to_local(ball.global_position).x)
		var center := sedan.to_global(_posed_body(Vector3(sign_x * 0.83, 0.18, 0.22), shell))
		var distance := center.distance_to(ball.global_position)
		var outward := sedan.global_basis.x * sign_x
		if distance < 4.5 or distance > 11.5 or outward.dot(center.direction_to(ball.global_position)) < 0.32:
			continue
		var crop := Rect2()
		var first := true
		var fully_in_front := true
		for z: float in [-0.44, 0.93]:
			for h: float in [0.045, 0.30]:
				var x := lerpf(0.86, 0.79, inverse_lerp(0.045, 0.30, h))
				var world := sedan.to_global(_posed_body(Vector3(sign_x * x, h, z), shell))
				if ball.is_position_behind(world):
					fully_in_front = false
					continue
				var px := ball.unproject_position(world)
				crop = Rect2(px, Vector2.ONE) if first else crop.expand(px)
				first = false
		if first or not fully_in_front or crop.size.x < 22 or crop.size.y < 6 or not Rect2(Vector2.ZERO, VIEW).grow(-25).encloses(crop):
			continue
		if not _visible(center + outward * 0.005, ball.global_position, sedan, actor):
			continue
		var lit := outward.dot(sunlight) > 0.16 and _visible(center + outward * 0.012, center + sunlight * 50.0, sedan, actor)
		var group := "sun" if lit else "shade"
		if _witness[group]:
			continue
		var local := Rect2i(crop.grow(7))
		print("GSA_OTA_SEDAN_GRIP_FRAMING ", JSON.stringify([group, tick, str(mark), roundf(distance * 100) / 100,
			roundf(outward.dot(sunlight) * 100) / 100, str(local)]))
		if _census:
			_witness[group] = true
			continue
		# All three draws observe one fixed frame of the real moving route,
		# with the active lamps, shader, wheels and camera state preserved.
		shell.material_override = stock
		var a := _pixels()
		shell.material_override = live
		var b := _pixels()
		shell.material_override = stock
		var aa := _pixels()
		shell.material_override = live
		if a.is_empty() or b.size() != a.size() or a != aa:
			_fail("Stock material A/A in the live route was not exact")
			return
		var evidence := _scan(a, b, local)
		print("GSA_OTA_SEDAN_GRIP_PIXELS ", JSON.stringify([group, evidence.x, evidence.y, evidence.z]))
		# The recessed grip must read at gameplay scale.
		if evidence.x >= 8 and evidence.y == 0 and evidence.z >= 7:
			_witness[group] = true
			var output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
			if not output.is_empty():
				var format := Image.FORMAT_RGBA8 if a.size()==VIEW.x*VIEW.y*4 else Image.FORMAT_RGB8
				for pair in [["before",a],["after",b]]:
					var img:=Image.create_from_data(VIEW.x,VIEW.y,false,format,pair[1])
					assert(img.save_png(output.path_join("sedan-grip-"+group+"-"+pair[0]+".png"))==OK)
		if _witness.sun and _witness.shade:
			break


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
