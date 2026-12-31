extends SceneTree
## Run with pinned Godot 4.7.2, after importing the game project.
const Street = preload("res://street/street.gd")

func _initialize() -> void:
	_build.call_deferred()

func _build() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Specify one output frontage-bank path")
		return
	# Exercise the original builder, never read the bank we are replacing.
	Street._frontage_preset_attempted = true
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	await process_frame
	await process_frame
	if root.gui_get_focus_owner() == null or root.gui_get_focus_owner().name != "Street":
		_fail("Could not focus the Street control")
		return
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	if current_scene == null or current_scene.name != "SaoDatum":
		_fail("Could not load the production Street")
		return
	var groups := {}
	for boxes: Array in Street._frontage_meshes:
		# The runtime retains the compiled mesh, not the original attributes.
		# Regenerate the source arrays to keep the bank exact before GPU packing.
		var arrays: Array = current_scene._indexed_frontage_boxes(boxes)
		if var_to_bytes(arrays) != var_to_bytes(current_scene._reference_box_arrays(boxes)):
			_fail("Indexed frontage did not match the original vertex attributes")
			return
		groups[boxes] = arrays
	var data := var_to_bytes(groups)
	if groups.is_empty() or data.size() > Street.FRONTAGE_SAMPLE_BYTES:
		_fail("Unexpected frontage bank size")
		return
	var payload := data.compress(FileAccess.COMPRESSION_ZSTD)
	var encoded := "GSF1".to_ascii_buffer()
	encoded.resize(8)
	encoded.encode_u32(4, data.size())
	encoded.append_array(Street._frontage_payload_digest(payload))
	encoded.append_array(payload)
	var decoded := Street._decode_frontage_preset(encoded)
	if var_to_bytes(decoded) != data:
		_fail("Bundled frontage did not restore exact keys and attributes")
		return
	var changed := encoded.duplicate()
	changed[changed.size() - 1] ^= 1
	if not Street._decode_frontage_preset(changed).is_empty():
		_fail("Corrupt frontage did not use the fallback")
		return
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	if f == null:
		_fail("Cannot write the frontage bank")
		return
	f.store_buffer(encoded)
	f.close()
	print("GSA_OTA_FRONTAGE_BANK_EXACT_PASS")
	quit(0)

func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
