extends SceneTree
const Human=preload("res://street/street_human.gd")
class Stock extends "res://street/street_human.gd":
	func _commuter_satchel_arrays(flap_crease := true, clasp_uv := true) -> Array:
		var rings: Array[Vector4] = [
			Vector4(0.914, 0.041, 0.011, -0.009),
			Vector4(0.928, 0.064, 0.020, -0.018),
			Vector4(0.982, 0.073, 0.025, -0.020),
			Vector4(1.021, 0.073, 0.022, -0.016),
			Vector4(1.027, 0.077, 0.026, -0.018),
			Vector4(1.076, 0.065, 0.024, -0.011),
			Vector4(1.088, 0.050, 0.015, -0.006),
		]
		# Let the filled canvas bow out under the turned edge.
		rings[1].y += 0.008
		rings[2].y += 0.010
		rings[3].y += 0.010
		rings[4].y += 0.009
		var bone_blend := [0.76, 0.69, 0.44, 0.20, 0.17, 0.09, 0.08]
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Worn canvas has a lighter turned edge, not a glossy pouch.
		var color := Color("#79614d")
		var faces := [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1),
			Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]
		for row in rings.size() - 1:
			for side in 10:
				for corner: Vector2i in faces:
					var layer := row + corner.x
					var angle := TAU * float(side + corner.y) / 10.0
					var rim: float = 0.055 if layer == 4 else 0.0
					var lift := 0.05 * maxf(-sin(angle), 0.0)
					var tone := color.lightened(rim + lift)
					var face := maxf(-sin(angle), 0.0)
					var flap: float = [0.0, 0.0, 0.0, 0.02, 1.0, 0.98, 0.64][layer]
					# Baked folded canvas: an umber gusset on the two side walls,
					# a light turned edge on the flap, and a soft shadow below it.
					var gusset := pow(absf(cos(angle)), 2.0) * (0.85 - 0.55 * flap)
					tone = tone.lerp(Color("#4f4438"), gusset * 0.69)
					var turned := Color("#d0b192") if layer == 4 else Color("#b59675")
					tone = tone.lerp(turned, flap * face)
					# A central settling fold breaks up the flat flap. The
					# original bright rolled edge and side gussets stay intact.
					if flap_crease and layer == 5 and face > 0.55:
						var crease := smoothstep(0.55, 0.95, face)
						tone = tone.lerp(Color("#715943"), 0.46 * crease)
					surface.set_color(tone.darkened(0.21 if layer in [0, 3] else 0.0))
					if clasp_uv:
						surface.set_uv(Vector2(float(side+corner.y)/10.0,1.0-inverse_lerp(0.914,1.088,rings[layer].x)))
					_limb_weights(surface, bone_blend[layer])
					surface.add_vertex(_satchel_point(rings[layer], angle, layer))
		for row in [0, rings.size() - 1]:
			var ring := rings[row]
			for side in 10:
				var angles := [float(side), float(side + 1)]
				if row == 0:
					angles.reverse()
				surface.set_color(color.darkened(0.18) if row == 0 else color.lightened(0.04))
				if clasp_uv:
					surface.set_uv(Vector2(0.25,0.0))
				_limb_weights(surface, bone_blend[row])
				surface.add_vertex(Vector3(0.066 - 0.32 * ring.w, ring.x, -0.081 + 0.948 * ring.w))
				for corner in angles:
					surface.set_color(color.darkened(0.18) if row == 0 else color.lightened(0.04))
					if clasp_uv:
						surface.set_uv(Vector2(0.25,0.0))
					_limb_weights(surface, bone_blend[row])
					surface.add_vertex(_satchel_point(ring, TAU * corner / 10.0, row))
		surface.generate_normals()
		surface.index()
		return surface.commit_to_arrays()
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var script: Script = Human
	if "--expect-tokenized" in OS.get_cmdline_user_args() and script.has_source_code():push_error("expected tokenized source");quit(1);return
	var a:=Stock.new()
	var b:=Human.new()
	root.add_child(a)
	root.add_child(b)
	a.set_process(false)
	b.set_process(false)
	for flap in [false,true]:
		for clasp in [false,true]:
			var x=a._commuter_satchel_arrays(flap,clasp)
			var y=b._commuter_satchel_arrays(flap,clasp)
			if var_to_bytes(x)!=var_to_bytes(y):push_error("surface mismatch");a.free();b.free();quit(1);return
	print("GSA_OTA_SATCHEL_SAMPLE_EXACT_PASS 4")
	# Retire both real figures; no stale joints or renderer resources.
	var aid:=a.get_instance_id()
	var bid:=b.get_instance_id()
	a.free();b.free()
	await process_frame
	if is_instance_id_valid(aid) or is_instance_id_valid(bid):push_error("figure teardown");quit(1);return
	print("GSA_OTA_SATCHEL_SAMPLE_NORMAL_EXIT_PASS")
	quit()
