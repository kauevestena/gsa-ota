extends SceneTree
## Rebuild the Street PCM bank with the same code used by its runtime fallback.
## From the repo root after importing with Godot 4.7.2:
## godot --headless --path game --script ../tools/generate_road_scrub.gd -- /absolute/output.pcm

const VehicleAudio = preload("res://street/vehicle_audio.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Specify one output PCM path")
		quit(1)
		return
	var out := FileAccess.open(args[0], FileAccess.WRITE)
	if out == null:
		push_error("Cannot write output PCM")
		quit(1)
		return
	var audio := VehicleAudio.new()
	out.store_buffer(audio._road_loop().data)
	out.store_buffer(audio._scrub_loop().data)
	out.close()
	audio._scrub.free()
	audio.free()
	quit()
