extends SceneTree
class Stock extends "res://street/street_human.gd":
	func _swing_upper_body(phase: float, amount: float, walking := false, swing_arms := true, display_arms := -1.0) -> void:
		var step_offset := 0.0 if surveyor else float(variant % 3 - 1) * 0.035
		var profile := Vector4(0.0, 1.0, 1.0, 1.0)
		var elbow_bias := Vector2.ZERO
		if walking and not surveyor:
			profile = WALK_STYLES[variant % WALK_STYLES.size()]
			elbow_bias = WALK_ELBOW_BIAS[variant % WALK_ELBOW_BIAS.size()]
		_body.position = Vector3(0.0, (0.005 + 0.018 * absf(sin(phase))) * amount, 0.0)
		_body.rotation.x = -profile.x * amount
		_body.rotation.y = -sin(phase) * 0.044 * profile.y * amount
		_body.rotation.z = (0.012 + step_offset + sin(phase) * 0.024) * amount
		if not swing_arms:
			return
		# Reaching for the wheel writes the full shoulder basis. Restore the
		# authored roll and scale before returning to a phase-only arm swing.
		if _arms_reaching:
			for side in 2:
				_shoulders[side].transform = _shoulder_rest[side]
			_arms_reaching = false
		var visible_strength := display_arms if display_arms >= 0.0 and walking and surveyor else amount
		for side in 2:
			var step := sin(phase + PI * side)
			var arm_gain := profile.z if side == 0 else profile.w
			_shoulders[side].rotation.x = -step * (0.28 + step_offset) * visible_strength * arm_gain
			if not surveyor and ((outfit_id == "work jacket" and side == 1) or
					(outfit_id == "quilted vest" and side == 0)):
				# These waiting poses turn the shoulder outside the swing plane.
				# Remove the last frame’s turn before applying the next overlay.
				var home := _shoulder_rest[side].basis.orthonormalized().get_euler()
				_shoulders[side].rotation.y = home.y
				_shoulders[side].rotation.z = home.z
			if walking and not surveyor and outfit_id == "work jacket" and side == 1:
				# The coat settles as the trailing elbow falls closer to the
				# hip, then opens again as the hand returns. This is carriage,
				# not a change to the gait, stride length or stance.
				var home := _shoulder_rest[side].basis.orthonormalized().get_euler()
				var trail := smoothstep(0.02, 0.89, step) * smoothstep(0.44, 0.94, amount)
				_shoulders[side].rotation.z = home.z - 0.073 * trail
				_shoulders[side].rotation.y = home.y + 0.062 * trail
			if not surveyor and outfit_id == "track jacket":
				# Let the forward hand follow a shallow outward arc rather
				# than swinging in one vertical plane. Ease in after it
				# passes the hip so the trailing sleeve and rest pose stay put.
				var home := _shoulder_rest[side].basis.orthonormalized().get_euler()
				var forward_swing := smoothstep(0.12, 0.82, -step) * smoothstep(0.48, 0.94, amount) if walking else 0.0
				_shoulders[side].rotation.z = home.z + (-0.057 if side == 0 else 0.057) * forward_swing
			if not surveyor and variant % WALK_STYLES.size() == 2:
				# The dock worker's broad arm swing passes outside the hip
				# on its way forward, then eases back toward the body.
				var outside := 0.081 * smoothstep(0.06, 0.82, -step) * amount if walking else 0.0
				var home := _shoulder_rest[side].basis.orthonormalized().get_euler()
				# Start each sample at the authored yaw, including both handovers.
				_shoulders[side].rotation.y = home.y
				_shoulders[side].rotation.z = home.z + (-outside if side == 0 else outside)
			var flex := maxf(0.0, -step)
			if walking and surveyor:
				# A free elbow continues forward just after its shoulder
				# reverses, then eases open without changing the shoulder arc.
				flex = smoothstep(0.02, 0.94, -sin(phase + PI * side - 0.42)) * 1.29
			if walking and not surveyor:
				var style := variant % WALK_STYLES.size()
				if style == 0:
					# The work-jacket resident lets the forearm follow the
					# shoulder through the reversal instead of snapping straight.
					# Fade from the existing stop pose with the walking blend.
					var lag := 0.35 if side == 0 else 0.53
					var relaxed := 1.30 * smoothstep(-0.20, 0.91, -sin(phase + PI * side - lag))
					flex = lerpf(flex, relaxed, smoothstep(0.40, 0.90, amount))
				if style == 2 or style == 3:
					# The hand follows the shoulder rather than hinging at
					# exactly the same instant. Ease through the straight arm.
					var delay := 0.29 if style == 2 else 0.20
					flex = smoothstep(0.0, 1.0, -sin(phase + PI * side - delay))
			_bend_elbow(side, 0.10 + step_offset + (flex * 0.17 * arm_gain + elbow_bias[side]) * visible_strength)

const Human = preload("res://street/street_human.gd")
const STEPS := 5000
var stock_models: Array[Node3D] = []
var candidate_models: Array[Node3D] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for variant in 6:
		var a := Stock.new()
		var b := Human.new()
		for actor in [a,b]:
			actor.surveyor = variant == 5
			actor.variant = variant if variant < 5 else 0
			actor.scale = Vector3.ONE * (0.93 + 0.025 * variant)
			root.add_child(actor)
			actor.set_process(false)
		stock_models.append(a)
		candidate_models.append(b)
	var count := 0
	for n in 501:
		for i in 6:
			var a := stock_models[i]
			var b := candidate_models[i]
			var distance := fposmod(n * 0.061 + i * 0.17, 13.0)
			var amount := fposmod(n * 0.021 + i * 0.11, 1.0)
			for actor in [a,b]:
				if n % 17 == 0:
					actor._arms_reaching = true
				if n % 5 == 0:
					actor.stride(distance, amount, 0.21)
				elif n % 5 == 1:
					actor.walk(distance, amount, 13.0, 0.0, amount * 0.86)
				elif n % 5 == 2:
					actor.jog(distance, amount, 0.01, amount * 0.86)
				elif n % 5 == 3:
					actor.stride(distance, amount, 0.21)
					actor.rest(distance, 1.0 - amount, 0.05, -0.04)
				else:
					actor._swing_upper_body(distance, amount, n % 5 != 0, n % 7 != 0, amount * 0.86)
			if _pose(a) != _pose(b):
				push_error("Exact swing mismatch: %d %d" % [n,i]);quit(1);return
			count += 1
	print("GSA_OTA_SWING_UPPER_BODY_EXACT_PASS ",count)
	if "--benchmark" in OS.get_cmdline_user_args():
		for mode in ["upper","walk"]:
			for set in [stock_models,candidate_models,candidate_models,stock_models,stock_models,candidate_models,candidate_models,stock_models]:
				var start := Time.get_ticks_usec()
				for n in STEPS:
					var distance := fposmod(n * 0.061, 13.0)
					var amount := fposmod(n * 0.021, 1.0)
					for actor in set:
						if mode == "upper":
							actor._swing_upper_body(distance, amount, true)
						else:
							actor.walk(distance,amount,13.0)
				print(mode," ","base" if set==stock_models else "candidate"," ",float(Time.get_ticks_usec()-start)/1000.0)
	for actor in stock_models+candidate_models:
		actor.free()
	for i in 4:await process_frame
	quit()

func _pose(a: Node3D) -> Array:
	var result := [a._body.transform,a._leg_rig.transform,a._head_pivot.transform,a._arms_reaching,a._tail_step]
	for rig: Skeleton3D in [a._waist_rig,a._neck_rig]:
		for bone in rig.get_bone_count():
			result.append(rig.get_bone_pose(bone))
	for side in 2:
		result.append(a._shoulders[side].transform)
		result.append(a._hips[side].transform)
		result.append(a._knees[side].transform)
		result.append(a._ankles[side].transform)
		var rig: Skeleton3D = a._arm_rigs[side]
		for bone in rig.get_bone_count():
			result.append(rig.get_bone_pose(bone))
		rig = a._trouser_rigs[side]
		for bone in rig.get_bone_count():
			result.append(rig.get_bone_pose(bone))
	return result
