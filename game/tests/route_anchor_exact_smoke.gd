extends SceneTree
## Verify the exact scalar anchor cache against the original uncached target.
const Human = preload("res://street/street_human.gd")
class Stock extends "res://street/street_human.gd":
	func _route_shoe_target(side: int, cycle: float, travel: float, cycles: float, middle: float) -> Transform3D:
		var phase := fposmod(cycle + 0.5 * side, 1.0)
		var touchdown := cycle - phase - ROUTE_ENDPOINT_PHASE
		var step_start := _route_stance_anchor(touchdown, cycles, middle)
		var track := step_start
		var lift := 0.0
		var roll := 0.0
		if phase > STANCE_FRACTION:
			var step_end := _route_stance_anchor(touchdown + 1.0, cycles, middle)
			var swing := inverse_lerp(STANCE_FRACTION, 1.0, phase)
			track = lerpf(step_start, step_end, smoothstep(0.0, 1.0, swing))
			var length_ratio := minf(absf(step_end - step_start) / middle, 1.0)
			var profile: Vector3 = RESIDENT_SWING[variant % RESIDENT_SWING.size()]
			var arc := sin(PI * swing)
			# Preserve exact planted targets and zero-height transition endpoints.
			lift = profile.x * length_ratio * arc * arc * (1.0 + profile.z * cos(PI * swing))
			# Forward is -Z: trail the toe after release, then raise it as
			# the foot reaches ahead. Both ends retain the flat planted pose.
			roll = -1.30 * profile.y * length_ratio * sin(TAU * swing) * arc
		var hip := _hips[side].position
		var target := Transform3D(Basis(Vector3.RIGHT, roll), Vector3(hip.x, SOLE_HEIGHT + lift, hip.z + travel - track))
		return global_transform * target

func _initialize() -> void:
	_run.call_deferred()

func _pose(actor: Node3D) -> Array:
	var r := [actor._body.transform,actor._leg_rig.transform,actor._head_pivot.transform]
	for i in 2:
		for node in [actor._hips[i],actor._knees[i],actor._ankles[i],actor._shoulders[i]]:
			r.append(node.transform)
		for rig in [actor._arm_rigs[i],actor._trouser_rigs[i],actor._waist_rig]:
			for bone in rig.get_bone_count():
				r.append(rig.get_bone_pose(bone))
	return r

func _run() -> void:
	var stock: Array[Node3D] = []
	var trial: Array[Node3D] = []
	for variant in 5:
		var old := Stock.new()
		var fresh := Human.new()
		for actor in [old,fresh]:
			actor.variant=variant
			actor.scale=Vector3.ONE*(.94+.026*variant)
			root.add_child(actor)
			actor.set_process(false)
		stock.append(old)
		trial.append(fresh)
	var probes:=0
	var poses:=0
	for length in [3.3,12.6,28.1,12.600001,12.6,3.3,0.8]:
		for i in 121:
			for v in 5:
				var a:=stock[v]
				var b:=trial[v]
				var d: float=length*float(i)/120.
				var gait:Vector3=a.route_gait(d,length)
				if gait.y>0:
					for side in 2:
						var old:Transform3D=a._route_shoe_target(side,gait.x,d/a.scale.x,gait.y,gait.z)
						var fresh:Transform3D=b._route_shoe_target(side,gait.x,d/b.scale.x,gait.y,gait.z)
						if var_to_bytes(old)!=var_to_bytes(fresh):
							return _fail("Cached route target diverged")
						probes+=1
				var weight:=float(i%13)/12.
				a.walk(d,weight,length)
				b.walk(d,weight,length)
				if var_to_bytes(_pose(a))!=var_to_bytes(_pose(b)):
					return _fail("Full walking rig diverged")
				poses+=1
	print("GSA_OTA_ROUTE_ANCHOR_TARGET_EXACT_PASS ",probes)
	print("GSA_OTA_ROUTE_ANCHOR_POSE_EXACT_PASS ",poses)
	if "--bench" in OS.get_cmdline_user_args():
		for mode in ["target","walk"]:
			for repeat in 6:
				for models in [stock,trial,trial,stock]:
					var t:=Time.get_ticks_usec()
					var total:=0.
					for i in 1200:
						var d:=12.6*float(i%300)/300.
						for model in models:
							if mode=="walk":
								model.walk(d,.77,12.6)
							else:
								var gait:Vector3=model.route_gait(d,12.6)
								for side in 2:
									var pose:Transform3D=model._route_shoe_target(side,gait.x,d/model.scale.x,gait.y,gait.z)
									total+=pose.origin.z
					print("ANCHOR_BENCH ",mode," ","old" if models==stock else "new"," ",Time.get_ticks_usec()-t," ",total)
	for frame in 2:
		await process_frame
	for node in stock+trial:
		node.queue_free()
	for frame in 3:
		await process_frame
	print("GSA_OTA_ROUTE_ANCHOR_NORMAL_EXIT_PASS")
	quit.call_deferred()

func _fail(why: String) -> void:
	push_error(why)
	quit(1)
