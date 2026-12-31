extends SceneTree
const Human=preload("res://street/street_human.gd")

class Stock extends Human:
	func look_sideways(yaw: float, eye_yaw := 0.0, notice := 0.0) -> void:
		_head_pivot.rotation.y = yaw
		_fit_neck()
		# Positive local yaw looks toward -X. Shift both irises in the same
		# direction within the existing eye paint, without rotating the eyelids.
		var step := roundi(clampf(-eye_yaw / EYE_YAW_LIMIT, -1.0, 1.0) * EYE_STEPS)
		if step != _eye_step:
			_eye_step = step
			for side in 2:
				_irises[side].mesh = _iris_meshes[side * (2 * EYE_STEPS + 1) + step + EYE_STEPS]
		if surveyor:
			return
		# A brief asymmetric brow lift accompanies noticing someone, not the
		# whole head turn. Swap only cached, individually fitted paint poses.
		var bias := clampf(-eye_yaw / EYE_YAW_LIMIT, -1.0, 1.0)
		for side in 2:
			var strength := clampf(notice, 0.0, 1.0) * (0.72 + 0.28 * bias * float(2 * side - 1))
			var raised := roundi(strength * BROW_STEPS)
			if raised != _brow_steps[side]:
				_brow_steps[side] = raised
				_brows[side].mesh = _brow_meshes[side * (BROW_STEPS + 1) + raised]

func _initialize()->void:
	_run.call_deferred()

func _model(v:int,stock:bool)->Node3D:
	var h:Node3D=Stock.new() if stock else Human.new()
	h.surveyor=v==5
	h.variant=v%5
	root.add_child(h)
	h.set_process(false)
	h.set_physics_process(false)
	return h

func _witness(h:Node3D)->Array:
	var result:Array=[h._head_pivot.transform,h._eye_step,h._brow_steps.duplicate(),
		h._neck_rig.get_bone_pose_position(1),h._neck_rig.get_bone_pose_rotation(1)]
	for pair in [h._irises,h._brows]:
		for mesh in pair:
			result.append(mesh.mesh.surface_get_arrays(0))
	return result

func _run()->void:
	var cases:=0
	for v in 6:
		var stock:=_model(v,true)
		var candidate:=_model(v,false)
		for cycle in 3:
			for gaze in [-1.0,-0.25,0.0,0.12,0.25,1.0]:
				for notice in [0.0,0.0,0.08,0.35,1.2,0.0,0.0,-0.2,0.0]:
					var yaw:float=gaze*0.7
					stock.look_sideways(yaw,gaze,notice)
					candidate.look_sideways(yaw,gaze,notice)
					if var_to_bytes(_witness(stock))!=var_to_bytes(_witness(candidate)):
						push_error("Neutral gaze changed rig or paint at "+str([v,cycle,gaze,notice]))
						quit(1)
						return
					cases+=1
		if "--bench" in OS.get_cmdline_user_args() and v==1:
			for repeat in 6:
				for arm in [stock,candidate,candidate,stock]:
					var start:=Time.get_ticks_usec()
					for i in 30000:
						arm.look_sideways(0.001*(i%200),0.002*(i%100),0.0 if i%40!=0 else 0.2)
					print("GAZE_BENCH ", "old" if arm==stock else "new"," ",Time.get_ticks_usec()-start)
		stock.queue_free()
		candidate.queue_free()
		await process_frame
	print("GSA_OTA_NEUTRAL_GAZE_EXACT_PASS ",cases)
	for i in 3:await process_frame
	print("GSA_OTA_NEUTRAL_GAZE_NORMAL_EXIT_PASS")
	quit.call_deferred()
