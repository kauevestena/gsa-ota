extends SceneTree

const Human = preload("res://street/street_human.gd")

func _initialize() -> void:
	var person := Human.new()
	# This mesh-only fixture never enters the tree. Own both normally
	# attached nodes so freeing the fixture also releases their objects.
	person.add_child(person._body)
	person.add_child(person._leg_rig)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var cases := 0
	for short in [false, true]:
		for rolled in [false, true]:
			# Reuse both hands across sleeve styles; custom sides use the original weld.
			for side in [-1.0, 1.0, -0.42, 0.37, 2.0, -1.0, 0.0, 1.0]:
				var samples: Array = person._forearm_arrays(short, rolled, side)
				digest.update(var_to_bytes(samples))
				cases += 1
	person.free()
	var sha := digest.finish().hex_encode()
	# Pinned against the previous single SurfaceTool build.
	if cases != 32 or sha != "e784d2d86053955f151ab93729360498c1251917de6fddd7d4d10548660203b1":
		push_error("Forearm array output changed: %s" % sha)
		quit(1)
		return
	print("GSA_OTA_EXACT_FOREARM_ARRAYS_PASS 32")
	quit(0)
