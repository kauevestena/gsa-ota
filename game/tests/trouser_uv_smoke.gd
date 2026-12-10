extends SceneTree
const Human = preload("res://street/street_human.gd")
const Footwear = preload("res://street/street_footwear.gd")
func _initialize() -> void:
	var h := Human.new()
	h.add_child(h._body)
	h.add_child(h._leg_rig)
	var ok := 0
	for drape in [0.0,0.52,1.0]:
		for c in [Footwear.CUTS[0].z, Footwear.CUTS[1].z, Footwear.CUTS[2].z, Footwear.CUTS[3].z, Footwear.CUTS[4].z, Footwear.CUTS[5].z]:
			var a: Array = h._trouser_arrays(false,c,drape)
			var mirror: Array = h._trouser_arrays(true,c,drape)
			var derived: Array = h._mirror_plain_trouser_samples(a)
			if var_to_bytes(derived) != var_to_bytes(mirror):
				push_error("Arrays differ at drape %s collar %s" % [drape,c])
				for i in a.size():
					if a[i] != null:
						print(i, " separate geometry and counts ", a[i].size(), "/", mirror[i].size(), " derived=", var_to_bytes(derived[i])==var_to_bytes(mirror[i]))
				h.free()
				quit(1)
				return
			ok += 1
	h.free()
	print("GSA_OTA_EXACT_MIRRORED_TROUSERS_PASS ", ok)
	quit(0)
