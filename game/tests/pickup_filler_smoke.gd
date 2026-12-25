extends SceneTree
const Pickup = preload("res://street/street_service_pickup.gd")
const VIEW := Vector2i(960, 540)
const CENTER := Vector3(-0.869, 0.157, 0.56)
const CORNERS := [Vector3(-0.869, 0.095, 0.456), Vector3(-0.869, 0.095, 0.664),
	Vector3(-0.869, 0.223, 0.664), Vector3(-0.869, 0.223, 0.456)]
const ROUTE := [[KEY_D,545], [KEY_W,190], [KEY_A,45], [KEY_NONE,150]]
const ORIGINAL_TRIANGLES := 930 # The four rounded wheels add exactly 64 triangles.
const ADDED_TRIANGLES := 22
const PLATE_TRIANGLES := 54
var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _census := DisplayServer.get_name() == "headless"

class StockFlap extends "res://street/street_service_pickup.gd":
	func _pickup_fuel_flap() -> void:
		pass

func _initialize() -> void:
	_run.call_deferred()

func _key(k: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _run() -> void:
	root.size = VIEW
	Pickup._pickup_samples = []
	var old := StockFlap.new().make_pickup()
	var prior := old.get_node("ServicePickupBody").mesh as ArrayMesh
	var collision: Vector3 = old.get_child(1).shape.size
	old.free()
	Pickup._pickup_samples = []
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Expected ordinary Street focus")
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	await scene_changed
	var body := current_scene.get_node("DepotServicePickup") as StaticBody3D
	var shell := body.get_node("ServicePickupBody") as MeshInstance3D
	var live := shell.mesh as ArrayMesh
	if collision != body.get_child(1).shape.size or not _scope(prior,live):
		return _fail("Unexpected pickup geometry or collider change")
	print("GSA_OTA_PICKUP_FILLER_SCOPE_PASS 930 952")
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var camera := root.get_camera_3d()
	var center := body.to_global(CENTER)
	var normal := body.global_basis * Vector3.LEFT
	var found := {}
	var accepted := {}
	var tick := 0
	RenderingServer.render_loop_enabled = false
	for leg: Array in ROUTE:
		var key: Key = leg[0]
		if key != KEY_NONE:
			_key(key,true)
		for _i in leg[1]:
			await physics_frame
			tick += 1
			var distance := camera.global_position.distance_to(center)
			var incidence := normal.dot(center.direction_to(camera.global_position))
			if not walker.is_on_floor() or distance < 3.0 or distance > 8.0 or incidence < 0.45 or (incidence > 0.60 and incidence < 0.65):
				continue
			var ray := PhysicsRayQueryParameters3D.create(center + normal * 0.01,camera.global_position)
			ray.exclude = [body.get_rid(),walker.get_rid()]
			if not body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				continue
			var rect := Rect2(camera.unproject_position(body.to_global(CORNERS[0])),Vector2.ZERO)
			for p: Vector3 in CORNERS:
				rect=rect.expand(camera.unproject_position(body.to_global(p)))
			if rect.size.x < 8 or rect.size.y < 6 or not root.get_visible_rect().grow(-15).encloses(rect):
				continue
			var label := "direct" if incidence >= 0.65 else "oblique"
			if not found.has(label) or rect.get_area() > found[label][0]:
				found[label]=[rect.get_area(),tick,distance,incidence,str(rect)]
				if not _census and not accepted.has(label) and _compare(shell,prior,live,Rect2i(rect.grow(4)),label,tick):
					accepted[label]=true
			if not _census and accepted.size()==2:
				break
		if key!=KEY_NONE:
			_key(key,false)
		if not _census and accepted.size()==2:
			break
	RenderingServer.render_loop_enabled=true
	print("GSA_OTA_PICKUP_FILLER_FRAMING ",JSON.stringify(found))
	shell.mesh=live
	if not await _retire_audio(walker):
		return _fail("Final walking audio did not retire before leaving Street")
	unload_current_scene()
	for i in 4:
		await process_frame
	if (_census and found.size()!=2) or (not _census and accepted.size()!=2):
		return _fail("Need two ordinary walking views")
	print("GSA_OTA_PICKUP_FILLER_FRAMING_PASS 2" if _census else "GSA_OTA_PICKUP_FILLER_NATIVE_PASS 2")
	quit()

func _scope(a: ArrayMesh, b: ArrayMesh) -> bool:
	if a.get_aabb()!=b.get_aabb() or a.get_surface_count()!=1 or b.get_surface_count()!=1:
		return false
	var x:=a.surface_get_arrays(0)
	var y:=b.surface_get_arrays(0)
	var xi: PackedInt32Array=x[Mesh.ARRAY_INDEX]
	var yi: PackedInt32Array=y[Mesh.ARRAY_INDEX]
	if xi.size()!=(ORIGINAL_TRIANGLES+PLATE_TRIANGLES)*3 or yi.size()!=(ORIGINAL_TRIANGLES+ADDED_TRIANGLES+PLATE_TRIANGLES)*3:
		return false
	for i in ORIGINAL_TRIANGLES*3:
		for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV]:
			if x[attr][xi[i]]!=y[attr][yi[i]]:
				return false
	for i in range(ORIGINAL_TRIANGLES*3,(ORIGINAL_TRIANGLES+ADDED_TRIANGLES)*3):
		var p: Vector3=y[Mesh.ARRAY_VERTEX][yi[i]]
		var n: Vector3=y[Mesh.ARRAY_NORMAL][yi[i]]
		if p.x < -0.8691 or p.x > -0.8672 or p.y < 0.0949 or p.y > 0.2231 or p.z < 0.4559 or p.z > 0.6641 or n.dot(Vector3.LEFT) <= 0.90:
			return false
	# The separate plate increment is identical in stock and live filler views.
	for i in range(ORIGINAL_TRIANGLES*3,xi.size()):
		for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV]:
			if x[attr][xi[i]]!=y[attr][yi[i+ADDED_TRIANGLES*3]]:
				return false
	return true

func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true,0.0)
	var image := root.get_texture().get_image()
	return image.get_data() if image!=null and image.get_size()==VIEW else PackedByteArray()

func _compare(shell: MeshInstance3D, stock: ArrayMesh, live: ArrayMesh, bounds: Rect2i, label: String, tick: int) -> bool:
	shell.mesh=stock
	var a:=_pixels()
	shell.mesh=live
	var b:=_pixels()
	shell.mesh=stock
	var repeat:=_pixels()
	shell.mesh=live
	if a.is_empty() or a.size()!=b.size() or a!=repeat:
		return false
	var stride:=a.size()/(VIEW.x*VIEW.y)
	if stride!=3 and stride!=4:
		return false
	var changed:=0
	var outside:=0
	var peak:=0
	for i in VIEW.x*VIEW.y:
		var off:=i*stride
		var delta:=maxi(absi(a[off]-b[off]),maxi(absi(a[off+1]-b[off+1]),absi(a[off+2]-b[off+2])))
		if delta>0 and not bounds.has_point(Vector2i(i%VIEW.x,i/VIEW.x)):
			outside+=1
		if delta>=4:
			changed+=1
			peak=maxi(peak,delta)
	print("GSA_OTA_PICKUP_FILLER_COMPARE ",JSON.stringify([label,tick,changed,outside,peak]))
	if changed<14 or outside!=0 or peak<6:
		return false
	if _output.is_empty():
		return true
	var fmt:=Image.FORMAT_RGBA8 if stride==4 else Image.FORMAT_RGB8
	for pair in [["before",a],["after",b]]:
		var image:=Image.create_from_data(VIEW.x,VIEW.y,false,fmt,pair[1])
		if image.save_png(_output.path_join("pickup-filler-"+label+"-"+pair[0]+".png"))!=OK:
			return false
	return true

# Native fixed-tick playback can run ahead of the Dummy mixer's real time.
# Release all walking keys first, then let that final sound finish before
# freeing Street. Preserve the same strict leak guards as existing reviews.
func _retire_audio(walker: CharacterBody3D) -> bool:
	if _census:
		return true
	var footsteps := walker._footsteps as AudioStreamPlayer3D
	if footsteps != null:
		var deadline := Time.get_ticks_msec() + 800
		while footsteps.playing and Time.get_ticks_msec() < deadline:
			OS.delay_msec(4)
			await process_frame
		if footsteps.playing:
			return false
	var grace := maxi(60, ceili(AudioServer.get_output_latency() * 2000.0))
	var deadline := Time.get_ticks_msec() + grace
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(4)
		await process_frame
	return true

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
