extends SceneTree
# Generate from production geometry by entering the real Street through Title.
const Human = preload("res://street/street_human.gd")
const Wardrobe = preload("res://street/street_wardrobe.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or (args.size() == 2 and args[1] != "--verify-producer"):
		push_error("Specify an output torso bank path")
		quit(1)
		return
	if ResourceLoader.exists("res://street/street_torso_bank.gd"):
		var bank := load("res://street/street_torso_bank.gd")
		bank.disable_for_regeneration()
		var producer: String = bank.producer_fingerprint(Human)
		print("TORSO_GEOMETRY_PRODUCER ", producer)
		if args.size() == 2 and producer != bank.PRODUCER:
			push_error("Torso geometry producer changed; regenerate the asset and its fingerprint")
			quit(1)
			return
	elif args.size() == 2:
		push_error("Torso geometry producer guard missing")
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
	if current_scene.scene_file_path != "res://street/street.tscn" or Human._torso_samples.size() != 6:
		push_error("Expected all six procedural Street torso profiles")
		quit(1)
		return
	var records := []
	for key in Human._torso_samples:
		records.append([key, Human._torso_samples[key]])
	var raw := var_to_bytes(["GSA_STREET_TORSO_GEOMETRY_V1", Wardrobe.FIELD_POCKETS, records])
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var out := FileAccess.open(args[0], FileAccess.WRITE)
	if out == null or packed.is_empty():
		push_error("Cannot write torso geometry bank")
		quit(2)
		return
	out.store_buffer(packed)
	out.close()
	print("TORSO_GEOMETRY_BANK ", records.size(), " ", raw.size(), " ", packed.size())
	quit()

func _key(held: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_ENTER
	e.physical_keycode = KEY_ENTER
	e.pressed = held
	Input.parse_input_event(e)
	Input.flush_buffered_events()
