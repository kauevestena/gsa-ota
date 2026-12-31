extends SceneTree
const Human=preload("res://street/street_human.gd")
func _initialize() -> void:
	_run.call_deferred()
func _model(surveyor: bool, variant: int) -> Node3D:
	var human=Human.new()
	human.surveyor=surveyor
	human.variant=variant
	root.add_child(human)
	human.set_process(false)
	return human
func _pose(human: Node3D) -> Array:
	var result=[human._body.transform,human._leg_rig.transform,human._head_pivot.transform]
	for side in 2:
		for joint in [human._shoulders[side],human._hips[side],human._knees[side],human._ankles[side]]:
			result.append(joint.transform)
		for rig in [human._arm_rigs[side],human._trouser_rigs[side],human._waist_rig,human._neck_rig]:
			for bone in rig.get_bone_count():
				result.append(rig.get_bone_pose(bone))
	return result
func _sample(m: Node3D, mode: int, k: int, stock: bool) -> void:
	var f:=float(k%250)/250.0
	var strength:=.06+.92*f
	# Fresh gait before each authored visual overlay, as in Street.
	if mode<2:
		m.clear_surveyor_easy_arm()
		m.jog(3.0+f,.8)
	else:
		m.walk(3.0+f,.76,12.6)
	match mode:
		0:
			m.rest(f*5.0,strength,.011,-.008)
			if stock:
				m._fit_shoulder(1)
		1:
			m.show_surveyor_easy_arm(strength)
			if stock:
				m._fit_shoulder(0)
		2:
			m.display_work_jacket_turn_release(.4+f*.18,1.0,strength)
			if stock:
				m._fit_shoulder(1)
		3:
			# Active part of the dock worker's wait-release envelope.
			m.settle_wait(.45+.45*f,-1.0)
			if stock:
				m._fit_shoulder(0)
func _run() -> void:
	var before: Array[Node3D]=[]
	var after: Array[Node3D]=[]
	for mode in 4:
		var surveyor:=mode<2
		var variant:=2 if mode==3 else 0
		before.append(_model(surveyor,variant))
		after.append(_model(surveyor,variant))
	var n:=0
	for k in 256:
		for mode in 4:
			_sample(before[mode],mode,k,true)
			_sample(after[mode],mode,k,false)
			if var_to_bytes(_pose(before[mode]))!=var_to_bytes(_pose(after[mode])):
				printerr("Shoulder overlay changed ",mode," ",k);quit(1);return
			n+=1
	print("GSA_OTA_SHOULDER_DUPLICATE_EXACT_PASS ",n)
	if "--benchmark" in OS.get_cmdline_user_args():
		for rep in 4:
			for stock in [true,false,false,true]:
				var models:=before if stock else after
				var t:=Time.get_ticks_usec()
				for k in 1800:
					for mode in 4:
						_sample(models[mode],mode,k,stock)
				print("SHOULDER_BENCH ",stock," ",Time.get_ticks_usec()-t)
	for actor in before+after:
		actor.free()
	for i in 4:await process_frame
	quit()
