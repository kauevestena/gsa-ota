extends SceneTree
## Regenerate samples through the genuine Street action and production builders.
const Human = preload("res://street/street_human.gd")
const Face = preload("res://street/street_face.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or (args.size() == 2 and args[1] != "--verify-producer"):
		push_error("Specify an output headwear bank path")
		quit(1)
		return
	if ResourceLoader.exists("res://street/street_headwear_bank.gd"):
		var bank := load("res://street/street_headwear_bank.gd")
		bank.disable_for_regeneration()
		var producer: String = bank.producer_fingerprint(Human, Face)
		print("HEADWEAR_PRODUCER ", producer)
		if args.size() == 2 and producer != bank.PRODUCER:
			push_error("Headwear producer changed; regenerate the asset and fingerprint")
			quit(1)
			return
	elif args.size() == 2:
		push_error("Headwear producer guard missing")
		quit(1)
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	await process_frame
	if root.gui_get_focus_owner() == null or root.gui_get_focus_owner().name != "Street":
		push_error("Street action not focused")
		quit(1)
		return
	_key(true)
	await process_frame
	_key(false)
	await scene_changed
	if current_scene.scene_file_path != "res://street/street.tscn":
		push_error("Street did not load")
		quit(1)
		return
	var shells := []
	for key in Human._hair_shell_samples:
		shells.append([key, Human._hair_shell_samples[key]])
	var caps := []
	for key in Human._cap_surface_samples:
		caps.append([key, Human._cap_surface_samples[key]])
	var maps := []
	for style in Human._hair_maps:
		var im: Image = Human._hair_maps[style].get_image()
		maps.append([style, im.get_width(), im.get_height(), im.has_mipmaps(), im.get_format(), im.get_data()])
	if [shells.size(), caps.size(), maps.size(), Human._close_crop_points.size()] != [4, 2, 4, 70]:
		push_error("Expected four shells, two caps, four maps and seventy authored crop points")
		quit(1)
		return
	var raw := var_to_bytes(["GSA_STREET_HEADWEAR_V1", shells, caps, maps, Human._close_crop_points])
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := FileAccess.open(args[0], FileAccess.WRITE)
	if out == null or packed.is_empty():
		push_error("Cannot write headwear bank")
		quit(2)
		return
	out.store_buffer(packed)
	out.close()
	print("HEADWEAR_BANK 4 2 4 ", raw.size(), " ", packed.size())
	quit()

func _key(held: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.physical_keycode = KEY_ENTER
	event.pressed = held
	Input.parse_input_event(event)
	Input.flush_buffered_events()
