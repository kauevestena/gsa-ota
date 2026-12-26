extends SceneTree
## Only a warmed, fixed-camera rendered comparison. No simulation timing,
## GPU FPS, or performance threshold is presumed before measuring.
const VIEW := Vector2i(960, 540)
const POINTS := [Vector3(-14.40,0,-19), Vector3(-14.40,0,18), Vector3(14,0,19),
	Vector3(14,0,-18), Vector3(-27.7,0,-4), Vector3(26,0,6)]
const NAMES := ["StreetLampPosts", "StreetLampArms", "StreetLampHeads"]
const SIZES := [Vector3(0.11,5.5,0.11), Vector3(1.22,0.11,0.11), Vector3(0.4,0.14,0.24)]
var _headless := DisplayServer.get_name() == "headless"
var _batches: Array[MultiMeshInstance3D] = []
var _stock: Node3D
var _street: Node3D

func _initialize() -> void: _run.call_deferred()
func _fail(why: String) -> void:
	push_error(why)
	quit(1)

func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _point(part: int, point: Vector3) -> Vector3:
	var reach := -signf(point.x)
	match part:
		0: return point + Vector3(0,2.9,0)
		1: return point + Vector3(-reach*0.61,5.64,0)
		_: return point + Vector3(-reach*1.23,5.60,0)

func _scope() -> bool:
	var materials: Array[Material] = [_street._steel, _street._steel, _street._paint]
	_stock = Node3D.new()
	_stock.name = "TestUnbatchedLamps"
	_stock.hide()
	_street.add_child(_stock)
	for part in 3:
		var node := _street.get_node_or_null(NAMES[part]) as MultiMeshInstance3D
		if node == null or node.material_override != materials[part] or node.multimesh.instance_count != POINTS.size():
			return false
		var box := node.multimesh.mesh as BoxMesh
		var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if box == null or box.size != SIZES[part] or node.cast_shadow != cast or node.transform != Transform3D.IDENTITY:
			return false
		_batches.append(node)
		for i in POINTS.size():
			var origin := _point(part, POINTS[i])
			if not _headless and node.multimesh.get_instance_transform(i) != Transform3D(Basis.IDENTITY, origin):
				return false
			var old := _street._box(_stock, origin, SIZES[part], materials[part]) as MeshInstance3D
			old.cast_shadow = cast
			if old.mesh.get_faces() != box.get_faces():
				return false
	return _stock.get_child_count() == 18 and _batches.size() == 3

func _set_batch(enabled: bool) -> void:
	for node in _batches:
		node.visible = enabled
	_stock.visible = not enabled

func _draw_pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != VIEW:return PackedByteArray()
	return image.get_data()

func _block(enabled: bool, expected: PackedByteArray) -> Dictionary:
	_set_batch(enabled)
	for i in 12:
		RenderingServer.force_draw(true, 0.0)
	if _draw_pixels() != expected:
		return {}
	var start := Time.get_ticks_usec()
	for i in 24:
		RenderingServer.force_draw(true, 0.0)
	var last := root.get_texture().get_image()
	var elapsed := Time.get_ticks_usec() - start
	if last == null or last.get_data() != expected:
		return {}
	return {"draw_us": elapsed / 24.0,
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}

func _measure(label: String) -> bool:
	_set_batch(false)
	var old := _draw_pixels()
	_set_batch(true)
	var fresh := _draw_pixels()
	_set_batch(false)
	if old.is_empty() or fresh != old or _draw_pixels() != old:
		push_error("Lamp batch changed the ordinary rendered view: " + label)
		return false
	var rows: Array[Dictionary] = []
	# Cross the arms within each fixed pose; no physics or game time advances.
	for enabled: bool in [false,true,true,false,true,false,false,true]:
		var row := _block(enabled, old)
		if row.is_empty():return false
		row["batch"] = enabled
		rows.append(row)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(old)
	print("GSA_OTA_STREET_LAMP_BATCH_PROFILE ",JSON.stringify({"view":label,"first_sha256":hash.finish().hex_encode(),"rows":rows,
		"adapter":RenderingServer.get_video_adapter_name()}))
	_set_batch(true)
	return true

func _run() -> void:
	root.size = VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Expected ordinary Title focus")
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	await scene_changed
	_street = current_scene
	if not _scope():
		return _fail("Street lamp geometry, material or shadow role differs from the original")
	print("GSA_OTA_STREET_LAMP_BATCH_HEADLESS_SCOPE_PASS 18 3" if _headless else "GSA_OTA_STREET_LAMP_BATCH_SCOPE_PASS 18 3")
	_set_batch(true)
	if _headless:
		_stock.queue_free()
		await process_frame
		quit()
		return
	RenderingServer.render_loop_enabled = false
	if not _measure("entry"):return _fail("Entry render failed")
	for leg in [[KEY_D,72],[KEY_W,200]]:
		_key(leg[0],true)
		for i in leg[1]:await physics_frame
		_key(leg[0],false)
		if not _measure("east" if leg[0] == KEY_D else "north"):
			return _fail("Walking render failed")
	_stock.queue_free()
	RenderingServer.render_loop_enabled=true
	var walker := _street.get_node("Walker")
	var audio := walker._footsteps as AudioStreamPlayer3D
	var deadline := Time.get_ticks_msec()+800
	while audio != null and audio.playing and Time.get_ticks_msec()<deadline:
		OS.delay_msec(4)
		await process_frame
	if audio != null and audio.playing:return _fail("Walking audio did not retire")
	var until := Time.get_ticks_msec()+maxi(40,ceili(AudioServer.get_output_latency()*2000.0))
	while Time.get_ticks_msec()<until:await process_frame
	_key(KEY_ESCAPE,true)
	await scene_changed
	_key(KEY_ESCAPE,false)
	if current_scene.scene_file_path!="res://Title.tscn":return _fail("Normal title exit missing")
	print("GSA_OTA_STREET_LAMP_BATCH_NATIVE_PASS 3")
	quit.call_deferred()
