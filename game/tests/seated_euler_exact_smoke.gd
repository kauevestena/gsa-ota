extends SceneTree
const Human=preload("res://street/street_human.gd")
class Stock extends "res://street/street_human.gd":
	func seated_at_wheel(steer: float, left_grip: Vector3, right_grip: Vector3,
			roll := 0.0, capture_glance := 0.0, reverse_glance := 0.0, fit_legs := true) -> void:
		# Every seated limb is posed again below. Only the neutral torso
		# setup and pelvis transform are needed before that final pose.
		_tail_step = Vector2.ZERO
		_swing_upper_body(0.0, 0.0, false, false)
		_leg_rig.transform = _body.transform
		if _arms_reaching:
			for side in 2:
				_shoulders[side].position = _shoulder_rest[side].origin
		var steer_amount := clampf(steer, -1.0, 1.0)
		_body.rotation.x = -0.065
		# Pivot at the seat instead of the character origin. Leave the thighs
		# and shoes fixed, and solve both palm contacts after shifting the chest.
		var seat := Vector3.UP * HIP_HEIGHT
		var neutral_seat := _body.basis * seat
		# Leave the reaching arm enough room at full left steering lock.
		var reverse_twist := 1.0 - 0.58 * smoothstep(0.14, 0.87, maxf(steer_amount, 0.0))
		_body.rotation.y = -0.13 * reverse_glance * reverse_twist
		_body.rotation.z = roll
		_body.position = neutral_seat - _body.basis * seat
		_fit_waist()
		_head_pivot.rotation.y = lerpf(steer_amount * 0.12, -0.80, reverse_glance)
		_head_pivot.rotation.x = 0.04 - 0.16 * capture_glance + 0.035 * reverse_glance
		_head_pivot.rotation.z = -0.34 * roll
		_fit_neck()
		for side in 2:
			# A built-in driver never leaves the seat; its hips, knees and
			# ankles keep this local pose while torso, hands and head move.
			if fit_legs:
				_hips[side].rotation.x = 1.42
				_bend_knee(side, -1.38)
				_ankles[side].rotation.x = -0.04
				_fit_ankle(side)
			_reach_arm(side, left_grip if side == 0 else right_grip)
		_arms_reaching = true

func _initialize() -> void:
	_run.call_deferred()

func _pose(a: Node3D) -> Array:
	var result := [a._body.transform,a._leg_rig.transform,a._head_pivot.transform,a._arms_reaching,a._tail_step]
	for rig: Skeleton3D in [a._waist_rig,a._neck_rig]:
		for bone in rig.get_bone_count():
			result.append(rig.get_bone_pose(bone))
	for side in 2:
		for limb in [a._shoulders[side],a._hips[side],a._knees[side],a._ankles[side]]:
			result.append(limb.transform)
		for rig: Skeleton3D in [a._arm_rigs[side],a._trouser_rigs[side]]:
			for bone in rig.get_bone_count():
				result.append(rig.get_bone_pose(bone))
	return result

func _run() -> void:
	var human_source: Script = Human
	if "--expect-tokenized" in OS.get_cmdline_user_args() and human_source.has_source_code():
		push_error("Expected exported tokenized human script");quit(1);return
	var stock:=Stock.new()
	var candidate:=Human.new()
	for actor in [stock,candidate]:
		actor.surveyor=true
		root.add_child(actor)
		actor.set_process(false)
	var count:=0
	for i in 3600:
		var steer:=sin(i*.061)
		var roll:=.08*cos(i*.032)
		var capture:=fposmod(i*.021,1.0)
		var reverse:=fposmod(i*.017,1.0)
		for actor in [stock,candidate]:
			actor.position=Vector3(14.2+sin(i*.03)*15.,.3,-14.+cos(i*.02)*13.)
			actor.rotation.y=sin(i*.01)*PI
			var l: Vector3=actor.to_global(Vector3(-.18,1.29,-.39))
			var r: Vector3=actor.to_global(Vector3(.18,1.29,-.39))
			actor.seated_at_wheel(steer,l,r,roll,capture,reverse,i%11==0)
		if var_to_bytes(_pose(stock))!=var_to_bytes(_pose(candidate)):
			push_error("Seated pose mismatch "+str(i));quit(1);return
		count+=1
	print("GSA_OTA_SEATED_EULER_EXACT_PASS ",count)
	if "--bench" in OS.get_cmdline_user_args():
		for repeat in 6:
			for actor in [stock,candidate,candidate,stock]:
				var start:=Time.get_ticks_usec()
				for i in 10000:
					var steer:=sin(i*.061)
					var roll:=.08*cos(i*.032)
					actor.position=Vector3(14.2+sin(i*.03)*15.,.3,-14.+cos(i*.02)*13.)
					actor.rotation.y=sin(i*.01)*PI
					actor.seated_at_wheel(steer,actor.to_global(Vector3(-.18,1.29,-.39)),actor.to_global(Vector3(.18,1.29,-.39)),roll,fposmod(i*.021,1.0),fposmod(i*.017,1.0),false)
				print("SEATED_EULER_BENCH ","old" if actor==stock else "new"," ", Time.get_ticks_usec()-start)
	for actor in [stock,candidate]:actor.queue_free()
	for i in 4:await process_frame
	print("GSA_OTA_SEATED_EULER_NORMAL_EXIT_PASS")
	quit.call_deferred()
