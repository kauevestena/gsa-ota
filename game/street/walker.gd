extends CharacterBody3D

const StreetHuman = preload("res://street/street_human.gd")
const FootstepAudio = preload("res://street/footstep_audio.gd")
const CameraClearance = preload("res://street/camera_clearance.gd")
var _camera_clearance := CameraClearance.new()
# A short wall-compressed view may sit inside the player's rendered body.
# Hide only our visual rig until clear of it, with hysteresis to avoid flicker.
const CAMERA_BODY_HIDE_DISTANCE_SQ := 0.85 * 0.85
const CAMERA_BODY_SHOW_DISTANCE_SQ := 1.05 * 1.05
var _camera_body_hidden := false
const WALK_SPEED := 4.5
const RELAXED_SPEED := 1.55
const RELAXED_CYCLE := 0.90
const CAMERA_OFFSET := Vector3(0, 1.45, 4.0)
var city_orbit_enabled:=false
var _city_orbit_yaw:=0.0
const BLOCKED_HEAD_LIMIT := deg_to_rad(22.0)
const DOOR_APPROACH_SPEED := 2.15
const STOP_STEP := 0.19
const PACE_SOLE_LIMIT := 3.5
const RELAXED_PACE_SOLE_LIMIT := 2.2
const PACE_CUT_WEIGHT_RATE := 7.0
const PACE_SKIM_HEIGHT := 0.020
const PACE_TURN_SKIM_EXIT := 0.070
const SUPPORT_RELEASE_PHASE := 0.73
const SUPPORT_DIP_BUDGET := 0.056
const JOG_CUT_ARM_RATE := 9.0
const FIELD_VEST_DWELL := 7.5
const FIELD_CAP_DWELL := 13.0
const FIELD_VEST_SECONDS := 1.07
const FIELD_VEST_RELEASE := 0.18
const FIELD_VEST_PERSONAL_SPACE := 1.40
const RESETS_FIELD_IDLE := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_E, KEY_C, KEY_F, KEY_Q,
	KEY_SHIFT, KEY_R, KEY_ENTER, KEY_SPACE]
const AIR_SHOE_TRAVEL := 0.082
# An instant stop or pace change can take over the next display tick.
# Cap the outstanding visual correction to bound that handoff, too.
const AIR_SHOE_DEBT := 0.165
const PACE_RELEASE_EDGE_TRAVEL := 0.154
const PACE_RELEASE_HEEL := Vector3(0.0, -StreetHuman.SOLE_HEIGHT, 0.069)
const PACE_RELEASE_TOE := Vector3(0.0, -StreetHuman.SOLE_HEIGHT, -0.183)
# Finish a sharp walk's existing foot plant before dropping the display guard.
var _turn_contact_window := 0.0
var _presented_shoes: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
# For a sharp relaxed-walk reversal, a held shoe gets one visual release
# and floor correction, rather than separate competing display poses.
var _walk_reverse_time := 0.0
var _walk_reverse_age := 0.0
var _walk_reverse_release: Array = [null, null]

var _presented_pace_cut := false

# Private visual replant prototype. The physics and contact solver are left
# intact; this owns both visible ankles for one short relaxed reversal.
var _relaxed_replant_age := -1.0
var _relaxed_replant_direction := Vector3.ZERO
var _relaxed_replant_support := -1
var _relaxed_replant_anchor := Transform3D.IDENTITY
var _relaxed_replant_start := Transform3D.IDENTITY
var _relaxed_replant_plant := Transform3D.IDENTITY


@onready var _camera: Camera3D = $"../Camera"
@onready var _field_wagon: Node3D = get_node_or_null("../SurveyCar")
var _avatar := StreetHuman.new()
var _gait := 0.0
var _relaxed_mix := 0.0
var _stride := 0.0
var _rest_clock := 0.0
var _field_seen_walk := false
var _field_checked := false
var _field_relax := 0.0
var _field_cap_checked := false
var _field_is_cap := false
var _field_people: Node3D
var _field_still_for := 0.0
var _field_age := -1.0
var _field_weight := 0.0
var _field_release_left := 0.0
var _field_release_from := 0.0
var _jog_cut_arms := -1.0
var _last_jog_weight := 0.0
var _cut_shoe_previous: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _cut_shoe_filter: Array[bool] = [false, false]
var _cut_shoe_ready := false
var _cut_dip := 0.0
var _blocked_yaw := 0.0
var _turn_look := 0.0
var _turn_chest := 0.0
var _turn_look_suppressed := false
var _wall_arm := Vector2.ZERO
var _pace_recovery := 0.0
var _pace_pose_strength := 0.0
# Render-only continuation of the authored stride on a sharp ground cut.
var _display_walk_weight := 0.0
var _pace_cut_smoothing := false
var _pace_prior_shoes: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _in_stance := [false, false]
var _shoe_held := [false, false]
var _planted_shoes: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _capsule := CapsuleShape3D.new()
var _sole_query: PhysicsRayQueryParameters3D
var _sole_query_rid := RID()
var _sole_query_mask := 0
var _footsteps: FootstepAudio
var _door_walk_start := Vector3.ZERO
var _door_walk_distance := 0.0
var _stop_seconds := -1.0
var _display_stop_load := 0.0
var _braking_world_axis := Vector3.RIGHT
var _stop_at: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _stop_first := 0
var _stopping_heel_side := -1
var _stopping_heel_lift := 0.0


func _ready() -> void:
	_capsule.height = 1.8
	_capsule.radius = 0.27
	var collision := CollisionShape3D.new()
	collision.shape = _capsule
	add_child(collision)
	_avatar.name = "StreetHuman"
	_avatar.surveyor = true
	_avatar.player_jog_hands = true
	_avatar.position.y = -0.90
	add_child(_avatar)
	if DisplayServer.get_name() != "headless":
		_footsteps = FootstepAudio.new()
		_footsteps.position = Vector3.DOWN * 0.8
		add_child(_footsteps)
	_camera.position = position + CAMERA_OFFSET
	_camera.look_at(position + Vector3.UP * 0.45)


func set_riding(riding: bool) -> void:
	_avatar.set_jog_fingers(0.0)
	_relaxed_replant_age = -1.0
	_display_stop_load = 0.0
	_turn_contact_window = 0.0
	_clear_wall_arm()
	_clear_field_idle()
	_avatar.clear_cut_air_shoes()
	_cut_shoe_ready = false
	_avatar.clear_jog_heel()
	set_physics_process(not riding)
	collision_layer = 0 if riding else 1
	visible = not riding
	_camera_body_hidden = false
	_avatar.visible = true
	velocity = Vector3.ZERO
	if riding:
		_stop_seconds = -1.0
		_stride = 0.0
		_clear_contacts()
		_cut_dip = 0.0
		_blocked_yaw = 0.0
		_turn_look = 0.0
		_turn_chest = 0.0
		_turn_look_suppressed = false
		_avatar.turn_chest_for_glance(0.0, 0.0)
		_avatar.look_sideways(0.0)
		_gait = 0.0
		_rest_clock = 0.0
	if _footsteps != null:
		_footsteps.stop()


func can_stand_at(target: Vector3, vehicle: RID) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _capsule
	query.transform = Transform3D(Basis.IDENTITY, target)
	query.exclude = [vehicle, get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func start_door_approach() -> void:
	_avatar.set_jog_fingers(0.0)
	_relaxed_replant_age = -1.0
	_display_stop_load = 0.0
	_turn_contact_window = 0.0
	_clear_wall_arm()
	_clear_field_idle()
	_avatar.clear_cut_air_shoes()
	_cut_shoe_ready = false
	_avatar.clear_jog_heel()
	_stop_seconds = -1.0
	set_physics_process(false)
	velocity = Vector3.ZERO
	_clear_contacts()
	_door_walk_start = global_position
	_door_walk_distance = 0.0
	if _footsteps != null:
		_footsteps.stop()


func approach_door(target: Vector3, handle: Vector3, delta: float) -> int:
	# Route to the handle under the ordinary player capsule; do not drag
	# through the car or through a curbside obstacle. -1 means interrupted.
	var horizontal := target - global_position
	horizontal.y = 0.0
	if horizontal.length() <= 0.012:
		var toward := handle - global_position
		var wanted := atan2(-toward.x, -toward.z)
		_avatar.rotation.y = rotate_toward(_avatar.rotation.y, wanted, delta * 9.0)
		_avatar.jog(0.0, 0.0)
		_update_camera(delta)
		return 1 if absf(angle_difference(_avatar.rotation.y, wanted)) < 0.01 else 0
	var before := global_position
	var step := horizontal.limit_length(DOOR_APPROACH_SPEED * delta)
	velocity = step / delta + Vector3.DOWN * 2.0
	move_and_slide()
	var actual := global_position - before
	actual.y = 0.0
	if actual.length_squared() < 0.000001 or actual.normalized().dot(step.normalized()) < 0.45:
		return -1
	_door_walk_distance += actual.length()
	var path := target - _door_walk_start
	path.y = 0.0
	var heading := atan2(-actual.x, -actual.z)
	_avatar.rotation.y = rotate_toward(_avatar.rotation.y, heading, delta * 9.0)
	var strength := minf(smoothstep(0.0, 0.15, _door_walk_distance),
		smoothstep(0.0, 0.18, horizontal.length()))
	_avatar.walk(_door_walk_distance, strength, path.length())
	_update_camera(delta)
	return 0


func stop_door_approach() -> void:
	_jog_cut_arms = -1.0
	_last_jog_weight = 0.0
	set_physics_process(true)
	velocity = Vector3.ZERO
	_stride = 0.0
	_gait = 0.0
	_avatar.jog(0.0, 0.0)


# This is only a presentation envelope for the visible shoulder/elbow swing.
# The sharp-turn foot solver keeps its original alignment and body weight.
func _step_jog_cut_arms(active: bool, alignment: float, wanted: float, delta: float) -> void:
	if not active:
		_jog_cut_arms = -1.0
	else:
		var prior := _jog_cut_arms if _jog_cut_arms >= 0.0 else _last_jog_weight
		if _jog_cut_arms >= 0.0 or (alignment < 0.94 and prior - wanted > 0.24):
			_jog_cut_arms = move_toward(prior, wanted, delta * JOG_CUT_ARM_RATE)
			if is_equal_approx(_jog_cut_arms, wanted):
				_jog_cut_arms = -1.0
	_last_jog_weight = wanted


var _late_pivot_boot_mask := 0
var _held_before_pivot := 0
var _release_pose_age := PackedInt32Array([0, 0])


# An earlier visual toe-off for a sharp jogging reversal. Keep actual
# foot plants, root and camera untouched; only the displayed shoe moves.
const JOG_TOE_OFF_WINDOW := 0.10
const JOG_TOE_OFF_LIFT := 0.016
var _jog_toe_off_time := 0.0
var _jog_toe_off_direction := Vector3.ZERO
var _jog_toe_off_targets: Array = [null, null]
# Keep an airborne boot's visual landing continuous on an open hard reversal.
# This is after the full foot solver and never adds a plant or delays steering.
const AIR_REJOIN_WINDOW := 0.10
const AIR_REJOIN_MAX_SHIFT := 0.145
const AIR_REJOIN_MAX_LIFT := 0.024
var _air_rejoin_time := 0.0
var _air_rejoin_direction := Vector3.ZERO
var _air_rejoin_side := -1


func _physics_process(delta: float) -> void:
	_held_before_pivot = int(_shoe_held[0]) | (int(_shoe_held[1]) << 1)
	for side in 2:
		_presented_shoes[side] = _avatar._shoes[side].global_transform
	if _wall_arm != Vector2.ZERO:
		_avatar.clear_wall_arm()
	_avatar.clear_field_vest_check()
	_avatar.clear_surveyor_easy_arm()
	_avatar.clear_cut_air_shoes()
	var last_heel_side := _avatar._display_heel_side
	var last_heel_lift := _avatar._display_heel_lift
	_avatar.clear_jog_heel()
	var movement := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		0.0,
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	).normalized()
	if city_orbit_enabled:
		var orbit:=float(Input.is_physical_key_pressed(KEY_Q))-float(Input.is_physical_key_pressed(KEY_R))
		_city_orbit_yaw=wrapf(_city_orbit_yaw+orbit*1.8*delta,-PI,PI)
		movement=movement.rotated(Vector3.UP,_city_orbit_yaw)
	var before_cycle := _player_cycle()
	var target_mix := float(Input.is_physical_key_pressed(KEY_SHIFT))
	if not is_equal_approx(target_mix, _relaxed_mix):
		_pace_recovery = 0.18
	else:
		_pace_recovery = maxf(0.0, _pace_recovery - delta)
	_relaxed_mix = move_toward(_relaxed_mix, target_mix, delta * 5.5)
	if not is_equal_approx(before_cycle, _player_cycle()):
		# Keep the same contact phase as the cycle length changes.
		_stride *= _player_cycle() / before_cycle
	var pace := lerpf(WALK_SPEED, RELAXED_SPEED, _pace_weight())
	velocity.x = movement.x * pace
	velocity.z = movement.z * pace
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	var previous := global_position
	if _pace_recovery > 0.0:
		for side in 2:
			_pace_prior_shoes[side] = _avatar._ankles[side].global_transform
	move_and_slide()
	var displacement := global_position - previous
	var ground_step := Vector2(displacement.x, displacement.z).length()
	var moving := ground_step > 0.003
	var before_facing: float = _avatar.rotation.y
	var blocked := movement != Vector3.ZERO and not moving and is_on_floor() and is_on_wall()
	if movement != Vector3.ZERO and not blocked:
		# When a wall redirects a grounded jog, face the path we actually
		# travel. The collision body reacts to keys before any posing.
		var facing := displacement if moving and is_on_floor() and is_on_wall() else movement
		_avatar.rotation.y = lerp_angle(_avatar.rotation.y, atan2(-facing.x, -facing.z), minf(1.0, delta * 12.0))
	var replant_eligible := target_mix == 1.0 and _relaxed_mix == 1.0 \
		and _pace_recovery == 0.0 and moving and is_on_floor() and not is_on_wall() \
		and _gait > 0.98 and get_floor_normal().y >= 0.98
	if not replant_eligible or movement.dot(_relaxed_replant_direction) < 0.96:
		_relaxed_replant_age = -1.0
	if replant_eligible and _relaxed_replant_age < 0.0 and _held_before_pivot == 3 \
			and absf(angle_difference(before_facing, atan2(-movement.x, -movement.z))) >= 2.65:
		_begin_relaxed_replant(previous, movement, angle_difference(before_facing, _avatar.rotation.y))
	_walk_reverse_release[0] = null
	_walk_reverse_release[1] = null
	if _relaxed_mix == 1.0 and _pace_recovery == 0.0 and moving and is_on_floor() \
			and not is_on_wall() and get_floor_normal().y > 0.98:
		var intent := atan2(-movement.x, -movement.z)
		if absf(angle_difference(before_facing, intent)) > 2.38:
			_walk_reverse_time = 0.27
		else:
			_walk_reverse_time = maxf(0.0, _walk_reverse_time - delta)
	else:
		_walk_reverse_time = 0.0
	_walk_reverse_age = _walk_reverse_age + delta if _walk_reverse_time > 0.0 else 0.0
	_jog_toe_off_targets[0] = null
	_jog_toe_off_targets[1] = null
	if _relaxed_mix == 0.0 and target_mix == 0.0 and _pace_recovery == 0.0 \
			and moving and is_on_floor() and not is_on_wall() \
			and _gait > 0.98 and get_floor_normal().y >= 0.98:
		if _held_before_pivot in [1, 2] and absf(angle_difference(before_facing, atan2(-movement.x, -movement.z))) >= 2.65:
			_jog_toe_off_time = JOG_TOE_OFF_WINDOW
			_jog_toe_off_direction = movement
		elif movement.dot(_jog_toe_off_direction) < 0.96:
			_jog_toe_off_time = 0.0
		else:
			_jog_toe_off_time = maxf(0.0, _jog_toe_off_time - delta)
	else:
		_jog_toe_off_time = 0.0
	if target_mix == 0.0 and _relaxed_mix == 0.0 and _pace_recovery == 0.0 and moving \
			and _gait > 0.98 and is_on_floor() and not is_on_wall() and get_floor_normal().y >= 0.98:
		var reversal := absf(angle_difference(before_facing, atan2(-movement.x, -movement.z))) >= 2.65
		if reversal and _held_before_pivot == 0 and _air_rejoin_time <= 0.0:
			_air_rejoin_side = -1
			_air_rejoin_time = AIR_REJOIN_WINDOW
			_air_rejoin_direction = movement
		elif movement.dot(_air_rejoin_direction) < 0.96:
			_air_rejoin_time = 0.0
		else:
			_air_rejoin_time = maxf(0.0, _air_rejoin_time - delta)
	else:
		_air_rejoin_time = 0.0
	var old_contact := _contact_index(_stride)
	var alignment := 1.0
	var travel_heading := 0.0
	if moving:
		_stride += ground_step
		travel_heading = atan2(-displacement.x, -displacement.z)
		var error := absf(angle_difference(_avatar.rotation.y, travel_heading))
		alignment = 1.0 - smoothstep(0.12, 0.85, error)
	if movement != Vector3.ZERO or not is_on_floor():
		_stop_seconds = -1.0
	elif not moving and _gait > 0.96 and _stop_seconds < 0.0:
		_start_jog_stop()
		_stopping_heel_side = last_heel_side
		_stopping_heel_lift = last_heel_lift
	_gait = move_toward(_gait, float(moving), delta * 8.0)
	var support_weight := 1.0 if moving and (_shoe_held[0] or _shoe_held[1]) else 0.0
	var jog_strength := _gait * maxf(alignment, support_weight)
	# A sharp heading change can switch the visual stride strength by a
	# full unit while the body and the stride advance normally. During a
	# pace blend, ease the authored pose itself rather than braking a boot
	# after the foot has been placed.
	if _pace_recovery > 0.0 and moving and is_on_floor() and _gait > 0.98:
		# Don't re-arm a new cut after the player has reached a full
		# walk. An already-blending pose can still finish its release.
		if _relaxed_mix < 1.0 and absf(jog_strength - _pace_pose_strength) > delta * PACE_CUT_WEIGHT_RATE:
			_pace_cut_smoothing = true
		if _pace_cut_smoothing:
			jog_strength = move_toward(_pace_pose_strength, jog_strength, delta * PACE_CUT_WEIGHT_RATE)
	else:
		_pace_cut_smoothing = false
	var release_walk := target_mix == 1.0 and _relaxed_mix == 1.0 and moving and is_on_floor() \
		and not is_on_wall() and _gait > 0.98 and support_weight == 0.0 and _turn_contact_window > 0.52
	# The early pivot window lets a released boot finish its swing briefly.
	# Do not send this weight back into gait, support or audio.
	_display_walk_weight = maxf(jog_strength, _display_walk_weight - 0.28) if release_walk else jog_strength
	_pace_pose_strength = jog_strength
	_step_jog_cut_arms(moving and is_on_floor() and _gait > 0.98 and _relaxed_mix == 0.0, alignment, jog_strength, delta)
	_cut_dip = move_toward(_cut_dip, 0.0, delta * 0.42)
	_sample_player_gait(jog_strength)
	_keep_jog_contacts(moving and is_on_floor(), alignment, jog_strength, target_mix < _relaxed_mix, delta)
	if _pace_recovery > 0.0 and moving and is_on_floor():
		_finish_pace_shoes(delta, alignment)
	if _stop_seconds >= 0.0:
		_settle_jog_stop(delta)
	var contact := _contact_index(_stride)
	if _footsteps != null and is_on_floor() and contact > old_contact and alignment > 0.55 and _gait > 0.45:
		_footsteps.landing(contact % 2 == 0)
	_rest_clock += delta
	_avatar.rest(_rest_clock, 1.0 - _gait if is_on_floor() else 0.0)
	if blocked or not is_zero_approx(_blocked_yaw):
		# An impossible step should not swivel both feet around the capsule.
		# A modest look acknowledges the requested direction until it clears.
		var desired := atan2(-movement.x, -movement.z)
		var offset := angle_difference(_avatar.rotation.y, desired)
		var look := clampf(offset * 0.60, -BLOCKED_HEAD_LIMIT, BLOCKED_HEAD_LIMIT) if blocked else 0.0
		_blocked_yaw = move_toward(_blocked_yaw, look, delta * 3.0)
		_avatar.turn_chest_for_glance(0.0, _blocked_yaw)
		_avatar.look_sideways(_blocked_yaw, _blocked_yaw * 0.35)
		_turn_look = 0.0
		_turn_chest = 0.0
		_turn_look_suppressed = false
	else:
		_show_turn_look(travel_heading, before_facing, moving and is_on_floor() and not is_on_wall(), delta)
	# Let the neck compensate for relaxed side-to-side weight transfer.
	# Leave sharp cuts, wall glances and the boarding pose authoritative.
	if is_on_floor() and not is_on_wall():
		var gaze_weight := _pace_weight() * _gait * alignment * \
			(1.0 - smoothstep(0.05, 0.24, absf(_turn_look)))
		_avatar.level_relaxed_head(gaze_weight)
	var catch_load := 0.0
	if _stop_seconds > 0.0 and _relaxed_mix == 0.0 and is_on_floor() and not is_on_wall():
		# The first recovery step catches the torso's forward weight.
		# This is presentation only, after the unmodified sole solver.
		var catch_time := _stop_seconds / STOP_STEP
		catch_load = smoothstep(0.06, 0.56, catch_time) * (1.0 - smoothstep(0.78, 1.68, catch_time))
	if catch_load > 0.0 and _display_stop_load == 0.0:
		_braking_world_axis = _avatar.global_basis.x.normalized()
	# Keep residual forward load along the old approach as the avatar
	# turns; turning the lean with the hips causes a head sweep on reentry.
	var unload_rate := 3.0 if moving else 6.0
	_display_stop_load = maxf(catch_load, _display_stop_load - delta * unload_rate)
	_avatar.display_jog_stop_load(_display_stop_load, _braking_world_axis)
	_tuck_wall_side_arm(moving, delta)
	_update_camera(delta)
	if moving and is_on_floor():
		var pace_weight := _pace_weight()
		var stance := lerpf(StreetHuman.JOG_STANCE, StreetHuman.STANCE_FRACTION, pace_weight)
		_avatar.show_jog_heel(_stride / _player_cycle(), stance, jog_strength * (1.0 - pace_weight))
	elif _stop_seconds >= 0.0 and _stopping_heel_side == _stop_first:
		# Carry the last airborne display offset into the visible stop, but
		# never use it to select the support foot or the settling targets.
		var decay := 1.0 - smoothstep(0.0, STOP_STEP, _stop_seconds)
		_avatar.show_jog_heel_lift(_stop_first, _stopping_heel_lift * decay)

	_update_air_shoe_cut(moving and is_on_floor() and _relaxed_mix == 0.0 and _gait > 0.98,
		alignment, ground_step)

	var clear_pace_cut := target_mix == 0.0 and _pace_recovery > 0.0 and _relaxed_mix == 0.0 \
		and moving and is_on_floor() and not is_on_wall() and _gait > 0.98
	var using_replant := _relaxed_replant_age >= 0.0 and _present_relaxed_replant(delta)
	if _walk_reverse_time > 0.0 and not using_replant:
		_show_walk_reverse_release()
	if clear_pace_cut and (alignment < 0.86 or _presented_pace_cut):
		_presented_pace_cut = _show_quick_pace_release() or _presented_pace_cut
	else:
		_presented_pace_cut = false
	if target_mix == 1.0 and _relaxed_mix >= 0.99 and is_on_floor() and not is_on_wall():
		# A grounded quarter-turn can dip the outer boot as it re-plants.
		# Keep the same display window: a 45-degree cut does not start it.
		if moving and absf(angle_difference(before_facing, travel_heading)) > 1.30:
			_turn_contact_window = 0.62
		elif _turn_contact_window > 0.0:
			_turn_contact_window = maxf(0.0, _turn_contact_window - delta)
		if _turn_contact_window > 0.0 and not using_replant:
			_show_grounded_turn_sole()
		if release_walk and not using_replant:
			_show_released_walk_arc(_display_walk_weight - jog_strength)
	else:
		_turn_contact_window = 0.0
	if _relaxed_mix == 0.0 and _pace_recovery == 0.0 and is_on_floor() and not is_on_wall() \
			and moving and _gait > 0.98 and alignment < 0.48 and get_floor_normal().y >= 0.98:
		_show_late_jog_pivot_boot(ground_step, absf(angle_difference(before_facing, travel_heading)) > 1.48)
	else:
		_late_pivot_boot_mask = 0
	if _relaxed_mix == 0.0 and _pace_recovery == 0.0 and is_on_floor() and not is_on_wall() \
			and moving and _gait > 0.98 and get_floor_normal().y >= 0.98:
		_show_released_pivot_support(ground_step, alignment)
	else:
		_release_pose_age[0] = 0
		_release_pose_age[1] = 0
	if _jog_toe_off_time > 0.0:
		_show_jog_toe_off()
	if _air_rejoin_time > 0.0 and _jog_toe_off_time <= 0.0:
		_show_air_rejoin(alignment)
	_update_field_idle(delta, moving)


# Begin a visual transfer only if both original shoes are already down.
# The first anchor stays at its previous world pose while the other replants.
func _begin_relaxed_replant(pivot: Vector3, direction: Vector3, turned: float) -> void:
	var floor_y := _avatar.global_position.y
	for foot: Transform3D in _presented_shoes:
		if absf(minf((foot * PACE_RELEASE_HEEL).y, (foot * PACE_RELEASE_TOE).y) - floor_y) > 0.008:
			return
	_relaxed_replant_direction = direction
	var separation := _presented_shoes[0].origin - _presented_shoes[1].origin
	_relaxed_replant_support = 0 if separation.dot(direction) > 0.0 else 1
	_relaxed_replant_anchor = _presented_shoes[_relaxed_replant_support]
	_relaxed_replant_start = _presented_shoes[1 - _relaxed_replant_support]
	_relaxed_replant_plant = Transform3D(
		Basis(Vector3.UP, signf(turned) * 1.35) * _relaxed_replant_start.basis,
		Vector3(pivot.x, floor_y + StreetHuman.SOLE_HEIGHT, pivot.z))
	_relaxed_replant_age = 0.0


func _present_relaxed_replant(delta: float) -> bool:
	const LAND := 4.0 / 60.0
	const RETURN := 10.0 / 60.0
	_relaxed_replant_age += delta
	if _relaxed_replant_age >= LAND + RETURN:
		_relaxed_replant_age = -1.0
		return false
	var support := _relaxed_replant_support
	var moving := 1 - support
	var anchor := _relaxed_replant_anchor
	var other := _relaxed_replant_plant
	if _relaxed_replant_age <= LAND + 0.0001:
		var t := clampf(_relaxed_replant_age / LAND, 0.0, 1.0)
		other = _relaxed_replant_start.interpolate_with(other, smoothstep(0.0, 1.0, t))
		other.origin.y += 16.0 * t * t * (1.0 - t) * (1.0 - t) * 0.025
	else:
		var t := clampf((_relaxed_replant_age - LAND) / RETURN, 0.0, 1.0)
		anchor = anchor.interpolate_with(_avatar._shoes[support].global_transform, smoothstep(0.0, 1.0, t))
		anchor.origin.y += 16.0 * t * t * (1.0 - t) * (1.0 - t) * 0.037
		other = other.interpolate_with(_avatar._shoes[moving].global_transform, smoothstep(0.22, 1.0, t))
	var poses := [anchor, other] if support == 0 else [other, anchor]
	var state := get_world_3d().direct_space_state
	var ground := _avatar.global_position.y
	for side in 2:
		var pose: Transform3D = poses[side]
		if _avatar._cut_display[side] or _avatar._display_heel_side == side:
			_relaxed_replant_age = -1.0
			return false
		var heel := pose * PACE_RELEASE_HEEL
		var toe := pose * PACE_RELEASE_TOE
		var hf := _sole_floor(state, heel, ground)
		var tf := _sole_floor(state, toe, ground)
		if not is_finite(hf) or not is_finite(tf) or absf(hf - tf) > 0.018:
			_relaxed_replant_age = -1.0
			return false
		pose.origin.y += maxf(0.0, maxf(hf - heel.y, tf - toe.y))
		var rel := _avatar._leg_rig.to_local(pose.origin) - _avatar._hips[side].position
		var reach := StreetHuman.THIGH + StreetHuman.SHIN - 0.002
		if rel.length() > reach:
			# Floor fitting can move this nominal pose past the exact IK sphere.
			# Reproject tiny numerical errors only, without changing floor height.
			var hip: Vector3 = _avatar._hips[side].global_position
			var d := pose.origin - hip
			var allowed := sqrt(maxf(0.0, (reach - 0.0001) * (reach - 0.0001) - d.y * d.y))
			var xz := Vector2(d.x,d.z)
			var adjustment := xz.limit_length(allowed) - xz
			if adjustment.length() <= 0.001:
				pose.origin += Vector3(adjustment.x, 0, adjustment.y)
				var edge_h := pose * PACE_RELEASE_HEEL
				var edge_t := pose * PACE_RELEASE_TOE
				var new_h := _sole_floor(state, edge_h, ground)
				var new_t := _sole_floor(state, edge_t, ground)
				if not is_finite(new_h) or not is_finite(new_t) or absf(new_h - hf) > 0.0005 \
						or absf(new_t - tf) > 0.0005:
					_relaxed_replant_age = -1.0
					return false
				pose.origin.y += maxf(0.0, maxf(new_h - edge_h.y, new_t - edge_t.y))
				rel = _avatar._leg_rig.to_local(pose.origin) - _avatar._hips[side].position
		if rel.length() > reach or rel.y >= 0.0 or absf(atan2(rel.x, -rel.y)) > 0.35:
			_relaxed_replant_age = -1.0
			return false
		poses[side] = pose
	for side in 2:
		_avatar.show_cut_releasing_shoe(side, poses[side])
	return true


# Smooth a nearly landed but unplanted boot during a sharp cut. The
# contact solver, other shoe and audio have already taken their normal paths.
func _show_late_jog_pivot_boot(step: float, sharp_turn: bool) -> void:
	var state := get_world_3d().direct_space_state
	var floor_y := _avatar.global_position.y
	for side in 2:
		var bit := 1 << side
		var carrying := (_late_pivot_boot_mask & bit) != 0
		_late_pivot_boot_mask &= ~bit
		if _shoe_held[side] or _avatar._cut_display[side] or _avatar._display_heel_side == side:
			continue
		var phase := fposmod(_stride / _player_cycle() + 0.5 * side, 1.0)
		if not ((sharp_turn and phase > 0.95) or (carrying and (phase > 0.95 or phase < 0.07))):
			continue
		var prior := _presented_shoes[side]
		var after := _avatar._shoes[side].global_transform
		var old_heel := prior * PACE_RELEASE_HEEL
		var old_toe := prior * PACE_RELEASE_TOE
		var heel := after * PACE_RELEASE_HEEL
		var toe := after * PACE_RELEASE_TOE
		var shift := maxf(heel.distance_to(old_heel), toe.distance_to(old_toe))
		if shift < maxf(0.18, step * 2.1) or minf(heel.y, toe.y) > floor_y + 0.065:
			continue
		for blend: float in [0.42, 0.56, 0.70, 0.83]:
			var pose := prior.interpolate_with(after, blend)
			var h := pose * PACE_RELEASE_HEEL
			var t := pose * PACE_RELEASE_TOE
			var h_floor := _sole_floor(state, h, floor_y)
			var t_floor := _sole_floor(state, t, floor_y)
			if not is_finite(h_floor) or not is_finite(t_floor) or absf(h_floor - t_floor) > 0.018:
				continue
			pose.origin.y += maxf(0.0, 0.009 + maxf(h_floor - h.y, t_floor - t.y))
			var drop := _avatar.jog_support_drop(side, pose)
			if drop > 0.033:
				continue
			pose.origin.y += drop + 0.002
			if _avatar.show_cut_releasing_shoe(side, pose):
				_late_pivot_boot_mask |= bit
				break


# If a sharp turn releases the load-bearing foot, keep the last visible
# pose as the start of its lift. Never adjust a retained physical plant.
func _show_released_pivot_support(step: float, alignment: float) -> void:
	var state := get_world_3d().direct_space_state
	var pavement := _avatar.global_position.y
	for side in 2:
		var was_held := (_held_before_pivot & (1 << side)) != 0
		var carried: int = _release_pose_age[side]
		_release_pose_age[side] = 0
		if _shoe_held[side] or _avatar._cut_display[side] or _avatar._display_heel_side == side:
			continue
		# The hips can be nearly aligned again by the time a quarter-turn
		# unloads the old support foot. Still require a real release and
		# a large measured visual jump; straight steps do not enter here.
		if not ((was_held and _in_stance[side] and alignment < 0.96) or (carried > 0 and carried < 4)):
			continue
		var prior := _presented_shoes[side]
		var after := _avatar._shoes[side].global_transform
		var heel := after * PACE_RELEASE_HEEL
		var toe := after * PACE_RELEASE_TOE
		var shift := maxf(heel.distance_to(prior * PACE_RELEASE_HEEL), toe.distance_to(prior * PACE_RELEASE_TOE))
		if shift < maxf(0.15, step * 1.9):
			continue
		for blend: float in [0.39, 0.54, 0.69, 0.82]:
			var pose := prior.interpolate_with(after, blend)
			var h := pose * PACE_RELEASE_HEEL
			var t := pose * PACE_RELEASE_TOE
			var h_floor := _sole_floor(state, h, pavement)
			var t_floor := _sole_floor(state, t, pavement)
			if not is_finite(h_floor) or not is_finite(t_floor) or absf(h_floor - t_floor) > 0.018:
				continue
			pose.origin.y += maxf(0.0, 0.016 + maxf(h_floor - h.y, t_floor - t.y))
			var drop := _avatar.jog_support_drop(side, pose)
			if drop > 0.033:
				continue
			pose.origin.y += drop + 0.002
			if _avatar.show_cut_releasing_shoe(side, pose):
				_release_pose_age[side] = carried + 1
				break


# Presentation only: leave collision, foot plants and travel untouched.
# Check the road under both contact edges; ignore steep or discontinuous hits.
func _show_walk_reverse_release() -> void:
	var ground := _avatar.global_position.y
	var state := get_world_3d().direct_space_state
	for side in 2:
		if _walk_reverse_release[side] == null or not _shoe_held[side] or _avatar._cut_display[side] \
				or _avatar._display_heel_side == side:
			continue
		var target: Transform3D = _walk_reverse_release[side]
		var heel := target * PACE_RELEASE_HEEL
		var toe := target * PACE_RELEASE_TOE
		var heel_y := _sole_floor(state, heel, ground)
		var toe_y := _sole_floor(state, toe, ground)
		if not is_finite(heel_y) or not is_finite(toe_y) or absf(heel_y - toe_y) > 0.018:
			continue
		target.origin.y += maxf(0.0, maxf(heel_y - heel.y, toe_y - toe.y))
		# Match the existing held-foot solver's lateral envelope. If the
		# display pose cannot reach, normal grounded handling still runs.
		_avatar.show_cut_releasing_shoe(side, target, 0.48)


func _show_grounded_turn_sole() -> void:
	if get_floor_normal().dot(Vector3.UP) < 0.98:
		return
	var floor_y := _avatar.global_position.y
	var state := get_world_3d().direct_space_state
	for side in 2:
		if _avatar._cut_display[side] or _avatar._display_heel_side == side:
			continue
		var pose := _avatar._shoes[side].global_transform
		var heel := pose * PACE_RELEASE_HEEL
		var toe := pose * PACE_RELEASE_TOE
		var lowest := minf(heel.y, toe.y)
		if lowest > floor_y + 0.006 or lowest < floor_y - 0.070:
			continue
		var heel_y := _sole_floor(state, heel, floor_y)
		var toe_y := _sole_floor(state, toe, floor_y)
		if not is_finite(heel_y) or not is_finite(toe_y) or absf(heel_y - toe_y) > 0.018:
			continue
		var lift := maxf(heel_y - heel.y, toe_y - toe.y)
		if lift > 0.001 and lift <= 0.060:
			pose.origin.y += lift
			_avatar.show_cut_releasing_shoe(side, pose)


func _sole_floor(state: PhysicsDirectSpaceState3D, edge: Vector3, ground: float) -> float:
	var start := Vector3(edge.x, ground + 0.080, edge.z)
	var end := Vector3(edge.x, ground - 0.080, edge.z)
	# Each heel/toe probe still intersects the current floor and mask.
	# Keep only its private query descriptor, not the returned height.
	var subject := get_rid()
	if _sole_query == null:
		_sole_query = PhysicsRayQueryParameters3D.create(start, end, collision_mask, [subject])
		_sole_query_rid = subject
		_sole_query_mask = collision_mask
	else:
		_sole_query.from = start
		_sole_query.to = end
		if _sole_query_rid != subject:
			_sole_query_rid = subject
			_sole_query.exclude = [subject]
		if _sole_query_mask != collision_mask:
			_sole_query_mask = collision_mask
			_sole_query.collision_mask = collision_mask
	var hit := state.intersect_ray(_sole_query)
	if hit.is_empty() or hit.normal.dot(Vector3.UP) < 0.98 or absf(hit.position.y - ground) > 0.018:
		return INF
	return hit.position.y


func _show_turn_look(heading: float, before_facing: float, turning_on_clear_ground: bool, delta: float) -> void:
	# The eyes and head begin facing an accepted turn while the feet and
	# shoulders follow their normal movement. Reversals keep the stock pose.
	var lead := 0.0
	if turning_on_clear_ground:
		var turn := angle_difference(_avatar.rotation.y, heading)
		if absf(angle_difference(before_facing, heading)) > 2.2:
			_turn_look_suppressed = true
		if absf(turn) < 0.08:
			_turn_look_suppressed = false
		if not _turn_look_suppressed and absf(turn) < 1.38:
			lead = clampf(turn * 0.72, -0.28, 0.28) * smoothstep(0.1, 0.35, absf(turn))
	elif _gait < 0.12:
		_turn_look_suppressed = false
	var had_turn := not is_zero_approx(_turn_look)
	_turn_look = move_toward(_turn_look, lead, delta * (4.2 if lead != 0.0 else 2.8))
	var had_chest := not is_zero_approx(_turn_chest)
	# Let the shoulders follow a beat behind the gaze, rotating only
	# the upper body about its waist, not the feet or the movement root.
	_turn_chest = lerpf(_turn_chest, _turn_look * 0.30, minf(1.0, delta * 13.0))
	if _turn_look_suppressed or absf(_turn_chest) < 0.001:
		_turn_chest = 0.0
	if _turn_look != 0.0 or had_turn or _turn_chest != 0.0 or had_chest:
		_avatar.turn_chest_for_glance(_turn_chest, _turn_look)
		_avatar.look_sideways(_turn_look - _turn_chest, _turn_look * 0.22)

func _clear_wall_arm() -> void:
	_wall_arm = Vector2.ZERO
	_avatar.clear_wall_arm()


func _tuck_wall_side_arm(moving: bool, delta: float) -> void:
	var along_wall := moving and is_on_floor() and is_on_wall()
	if not along_wall and _wall_arm == Vector2.ZERO:
		return
	var target := Vector2.ZERO
	if along_wall:
		for i in get_slide_collision_count():
			var contact := get_slide_collision(i)
			if not contact.get_collider() is StaticBody3D:
				continue
			var away := contact.get_normal()
			if absf(away.y) > 0.25:
				continue
			var side := -away.dot(_avatar.global_basis.x)
			target.x = maxf(target.x, smoothstep(0.55, 0.90, -side))
			target.y = maxf(target.y, smoothstep(0.55, 0.90, side))
	for side in 2:
		_wall_arm[side] = move_toward(_wall_arm[side], target[side], delta * (12.0 if target[side] > 0.0 else 8.0))
	if _wall_arm != Vector2.ZERO:
		_avatar.tuck_wall_arm(_wall_arm)


func _clear_field_idle() -> void:
	_avatar.clear_field_vest_check()
	_avatar.clear_surveyor_easy_arm()
	_field_still_for = 0.0
	_field_age = -1.0
	_field_weight = 0.0
	_field_release_left = 0.0
	_field_release_from = 0.0
	_field_seen_walk = false
	_field_checked = false
	_field_cap_checked = false
	_field_is_cap = false
	_field_relax = 0.0


func _update_field_idle(delta: float, moved: bool) -> void:
	if moved:
		_field_seen_walk = true
	var activity := moved or not is_on_floor() or _gait > 0.0 or _stop_seconds >= 0.0
	for key in RESETS_FIELD_IDLE:
		activity = activity or Input.is_physical_key_pressed(key)
	if activity:
		_field_checked = false
		_field_cap_checked = false
	# A door or another person at conversational distance is not a free idle.
	# Neither can re-arm a check already performed in this release window.
	var quiet := _field_seen_walk and (not _field_cap_checked or _field_age >= 0.0)
	if activity or (quiet and not _field_idle_has_space()):
		if _field_age >= 0.0 and _field_weight > 0.0:
			_field_release_left = FIELD_VEST_RELEASE
			_field_release_from = _field_weight
		_field_age = -1.0
		_field_still_for = 0.0
	elif quiet:
		var before := _field_still_for
		_field_still_for += delta
		if not _field_checked and before < FIELD_VEST_DWELL and _field_still_for >= FIELD_VEST_DWELL:
			_field_age = 0.0
			_field_is_cap = false
			_field_checked = true
		elif not _field_cap_checked and before < FIELD_CAP_DWELL and _field_still_for >= FIELD_CAP_DWELL:
			_field_cap_checked = true
			if _field_cap_has_space():
				_field_age = 0.0
				_field_is_cap = true
	if _field_age >= 0.0:
		_field_age += delta
		_field_weight = smoothstep(0.0, 0.35, _field_age) * (1.0 - smoothstep(0.58, FIELD_VEST_SECONDS, _field_age))
		if _field_age >= FIELD_VEST_SECONDS:
			_field_age = -1.0
	elif _field_release_left > 0.0:
		_field_release_left = maxf(0.0, _field_release_left - delta)
		_field_weight = _field_release_from * smoothstep(0.0, FIELD_VEST_RELEASE, _field_release_left)
	else:
		_field_weight = 0.0
	# A short, quiet weight shift between walking and either equipment
	# check. Keep the right hand free for the existing vest/cap gestures.
	var ease := smoothstep(1.3, 2.8, _field_still_for) * (1.0 - smoothstep(4.8, 6.2, _field_still_for))
	_field_relax = move_toward(_field_relax, ease, delta * 4.0)
	_avatar.show_surveyor_settled_lean(_field_relax)
	_avatar.show_surveyor_easy_arm(_field_relax)
	_avatar.show_field_vest_check(_field_weight, _field_is_cap)


func _field_cap_has_space() -> bool:
	# The higher gesture needs room around the head. Check only once when
	# arming it; an elbow should not lift into a nearby facade or parked car.
	var reach := SphereShape3D.new()
	reach.radius = 0.40
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = reach
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.65)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _field_idle_has_space() -> bool:
	# Cache the street's existing resident container, not a scene-wide search.
	# It is populated during the parent street's ready, after this Walker.
	if _field_wagon == null or global_position.distance_squared_to(_field_wagon.global_position) < 4.3 * 4.3:
		return false
	if _field_people == null:
		_field_people = get_node_or_null("../Pedestrians")
	if _field_people == null:
		return false
	for index in _field_people.get_child_count():
		var person := _field_people.get_child(index) as Node3D
		var offset := person.global_position - global_position
		if offset.x * offset.x + offset.z * offset.z < FIELD_VEST_PERSONAL_SPACE * FIELD_VEST_PERSONAL_SPACE:
			return false
	return true


func _show_released_walk_arc(strength: float) -> void:
	# The existing contact solver remains authoritative. Bridge only a
	# released swing on a clear, nearly level surface.
	if strength < 0.001 or get_floor_normal().dot(Vector3.UP) < 0.98:
		return
	var state := get_world_3d().direct_space_state
	var ground := _avatar.global_position.y
	var cycle := _avatar.route_gait(_stride, 0.0).x
	for side in 2:
		if _in_stance[side] or _shoe_held[side] or _avatar._cut_display[side]:
			continue
		var phase := fposmod(cycle + 0.5 * side, 1.0)
		var stance := StreetHuman.STANCE_FRACTION
		if phase <= stance:
			continue
		var swing := inverse_lerp(stance, 1.0, phase)
		# Same local stride curve as StreetHuman._walk_shoes. This adds
		# only the difference between the authored and display weights.
		var metres := 0.90 + float(_avatar.variant % 5) * 0.025
		var offset := metres * (stance * 0.5 + (1.0 - stance) * swing - smoothstep(0.0, 1.0, swing))
		var rise := 0.105 * pow(sin(PI * swing), 2.0) - 0.007
		var target := _avatar._shoes[side].global_transform
		target.origin += _avatar.global_basis * Vector3(0.0, rise * strength, offset * strength)
		var heel := target * PACE_RELEASE_HEEL
		var toe := target * PACE_RELEASE_TOE
		var floor_heel := _sole_floor(state, heel, ground)
		var floor_toe := _sole_floor(state, toe, ground)
		if not is_finite(floor_heel) or not is_finite(floor_toe) or absf(floor_heel - floor_toe) > 0.018:
			continue
		target.origin.y += maxf(0.0, maxf(floor_heel - heel.y, floor_toe - toe.y) + 0.001)
		var drop := _avatar.jog_support_drop(side, target)
		if is_finite(drop) and drop < 0.035:
			target.origin.y += drop + 0.002
			_avatar.show_cut_releasing_shoe(side, target)


func _update_air_shoe_cut(active: bool, alignment: float, step: float) -> void:
	for side in 2:
		var nominal := _avatar.to_local(_avatar._shoes[side].global_position)
		var prior := _cut_shoe_previous[side]
		var correction: bool = _cut_shoe_ready and active and not _in_stance[side] and not _shoe_held[side]
		# The separate trailing heel presentation, where applicable, already
		# owns the existing cuff pose. Don't stack display solvers.
		correction = correction and _avatar._display_heel_side != side
		if correction:
			var phase := fposmod(_stride / _player_cycle() + 0.5 * side, 1.0)
			var diff := nominal - prior
			var ticks_left := (1.0 - phase) * _player_cycle() / maxf(0.04, step)
			if alignment < 0.82 and absf(diff.z) > 0.155 and ticks_left > 1.6:
				_cut_shoe_filter[side] = true
			elif absf(diff.z) < AIR_SHOE_TRAVEL:
				_cut_shoe_filter[side] = false
			if _cut_shoe_filter[side]:
				var cap := maxf(AIR_SHOE_TRAVEL, absf(diff.z) / maxf(1.0, ticks_left - 0.35))
				var target := nominal
				target.z = nominal.z + clampf(move_toward(prior.z, nominal.z, cap) - nominal.z, -AIR_SHOE_DEBT, AIR_SHOE_DEBT)
				# Keep a moving sole clearly above the road during suspension.
				var carry := minf(1.0, absf(nominal.z - target.z) / 0.12)
				target.y = maxf(nominal.y, move_toward(prior.y, nominal.y + 0.045 * carry, 0.070))
				var hip := _avatar._leg_rig.transform * _avatar._hips[side].position
				var planar := Vector2(target.x - hip.x, target.z - hip.z)
				var reach := StreetHuman.THIGH + StreetHuman.SHIN - 0.004
				target.y = maxf(target.y, hip.y - sqrt(maxf(0.0, reach * reach - planar.length_squared())))
				if _avatar.show_cut_air_shoe(side, target):
					nominal = target
				else:
					_cut_shoe_filter[side] = false
		else:
			_cut_shoe_filter[side] = false
		_cut_shoe_previous[side] = nominal
	_cut_shoe_ready = active


func _show_quick_pace_release() -> bool:
	var adjusted := false
	var pavement := _avatar.global_position.y
	for side in 2:
		if _avatar._cut_display[side] or _avatar._display_heel_side == side:
			continue
		var prior := _presented_shoes[side]
		var pose := _avatar._shoes[side].global_transform
		var old_heel := prior * PACE_RELEASE_HEEL
		var old_toe := prior * PACE_RELEASE_TOE
		var heel := pose * PACE_RELEASE_HEEL
		var toe := pose * PACE_RELEASE_TOE
		if maxf(minf(heel.y, toe.y), minf(old_heel.y, old_toe.y)) - pavement > 0.074:
			continue
		var shift_heel := Vector2(old_heel.x - heel.x, old_heel.z - heel.z)
		var shift_toe := Vector2(old_toe.x - toe.x, old_toe.z - toe.z)
		if maxf(shift_heel.length(), shift_toe.length()) <= 0.170:
			continue
		# Keep the authored yaw and pitch. Translate into the intersection
		# of the two sole-edge limits instead of limiting the ankle alone.
		var correction := Vector2.ZERO
		for iteration in 8:
			correction = shift_heel + (correction - shift_heel).limit_length(PACE_RELEASE_EDGE_TRAVEL)
			correction = shift_toe + (correction - shift_toe).limit_length(PACE_RELEASE_EDGE_TRAVEL)
		if maxf(correction.distance_to(shift_heel), correction.distance_to(shift_toe)) > PACE_RELEASE_EDGE_TRAVEL + 0.001:
			continue
		if correction.length_squared() > 0.10 * 0.10:
			continue
		var target := pose
		target.origin += Vector3(correction.x, maxf(0.0, pavement + 0.012 - minf(heel.y, toe.y)), correction.y)
		var extra := _avatar.jog_support_drop(side, target)
		if not is_finite(extra) or extra > 0.028:
			continue
		target.origin.y += extra
		# The original release sometimes brushes the pavement between two
		# swings. Let the toe make that brief contact at a modest pitch
		# instead of extending the period when both shoes are airborne.
		var tipped := target
		if _presented_pace_cut and minf(heel.y, toe.y) - pavement < 0.006:
			tipped = _release_toe_brush(target, pavement)
		var new_heel := tipped * PACE_RELEASE_HEEL
		var new_toe := tipped * PACE_RELEASE_TOE
		var heel_step := Vector2(new_heel.x - old_heel.x, new_heel.z - old_heel.z).length()
		var toe_step := Vector2(new_toe.x - old_toe.x, new_toe.z - old_toe.z).length()
		if maxf(heel_step, toe_step) <= 0.162 \
				and _avatar.show_cut_releasing_shoe(side, tipped):
			adjusted = true

	return adjusted


func _release_toe_brush(boot: Transform3D, pavement: float) -> Transform3D:
	var limit := deg_to_rad(12.0)
	var height := pavement + 0.004
	var most_tipped := boot
	most_tipped.basis = boot.basis * Basis(Vector3.RIGHT, -limit)
	var toe := boot * PACE_RELEASE_TOE
	var tip := most_tipped * PACE_RELEASE_TOE
	if toe.y <= height or tip.y > height:
		return boot
	var low := 0.0
	var high := limit
	var trial := boot
	for iteration in 10:
		var halfway := (low + high) * 0.5
		trial.basis = boot.basis * Basis(Vector3.RIGHT, -halfway)
		var toe_y := (trial * PACE_RELEASE_TOE).y
		if toe_y > height:
			low = halfway
		else:
			high = halfway
	trial.basis = boot.basis * Basis(Vector3.RIGHT, -high)
	if (trial * PACE_RELEASE_HEEL).y < pavement + 0.010:
		return boot
	return trial


# Let the collision body stop immediately; only the visible feet take the
# final steps. Preserve the lower shoe while the other comes under the hip.
func _start_jog_stop() -> void:
	_stop_seconds = 0.0
	for side in 2:
		_stop_at[side] = _avatar._ankles[side].global_transform
	_stop_first = 0 if _stop_at[0].origin.y > _stop_at[1].origin.y else 1


func _settle_jog_stop(delta: float) -> void:
	_stop_seconds += delta
	var targets: Array[Transform3D] = []
	var support := 0.0
	for side in 2:
		var offset := 0.0 if side == _stop_first else STOP_STEP
		var u := clampf((_stop_seconds - offset) / STOP_STEP, 0.0, 1.0)
		var neutral := _avatar.global_transform * Transform3D(Basis.IDENTITY, Vector3(
			_avatar._hips[side].position.x, StreetHuman.SOLE_HEIGHT, _avatar._hips[side].position.z))
		# Lift before translating; a grounded sole should not scuff sideways.
		var t := _stop_at[side].interpolate_with(neutral, smoothstep(0.23, 0.77, u))
		t.origin.y = lerpf(_stop_at[side].origin.y, neutral.origin.y, smoothstep(0.0, 1.0, u))
		t.origin.y += 0.082 * pow(sin(PI * u), 2.0)
		targets.append(t)
		support = maxf(support, _avatar.jog_support_drop(side, t))
	if not is_finite(support) or support > 0.14:
		_stop_seconds = -1.0
		return
	_avatar._leg_rig.position.y -= support
	_avatar._body.position.y -= support
	for side in 2:
		_avatar.hold_jog_shoe(side, targets[side])
	if _stop_seconds >= 2.0 * STOP_STEP:
		_stop_seconds = -1.0


func _clear_contacts() -> void:
	for side in 2:
		_in_stance[side] = false
		_shoe_held[side] = false


func _pace_weight() -> float:
	return smoothstep(0.0, 1.0, _relaxed_mix)


func _player_cycle() -> float:
	return lerpf(StreetHuman.JOG_CYCLE_METRES, RELAXED_CYCLE, _pace_weight())


func _walk_pose(distance: float, weight: float, display_arms := -1.0) -> void:
	# A relaxed reversal already eases the old support for the arms.
	# Use the same brief release for visible chest height only.
	_avatar.walk(distance, weight, 0.0, 0.0, display_arms, display_arms)
	if _cut_dip > 0.0:
		_avatar._leg_rig.position.y -= _cut_dip
		_avatar._body.position.y -= _cut_dip


func _sample_player_gait(weight: float) -> void:
	if _relaxed_mix == 0.0:
		_avatar.jog(_stride, weight, _cut_dip, _jog_cut_arms)
	elif _relaxed_mix == 1.0:
		# Carry only the visible arm swing across the brief old support release.
		var arms := _display_walk_weight if _walk_reverse_time > 0.0 and _display_walk_weight > weight else -1.0
		_walk_pose(_stride, weight, arms)
	else:
		# Blend at matched footfall phase, not between unrelated times.
		# Ordinary jogging/walking don't need to allocate these pose arrays.
		var phase := _stride / _player_cycle()
		_avatar.jog(phase * StreetHuman.JOG_CYCLE_METRES, weight, _cut_dip)
		var running := _avatar.entry_pose()
		_walk_pose(phase * RELAXED_CYCLE, weight)
		var walking := _avatar.entry_pose()
		_avatar.apply_entry_pose(running, walking, _pace_weight())
	# Set just the grip after pose blending; no shoulder or gait state changes.
	_avatar.set_jog_fingers(smoothstep(0.24, 0.84, weight) * (1.0 - _pace_weight()))


func _finish_pace_shoes(delta: float, alignment: float) -> void:
	# A cut dip or held target might survive the crossfade. Restore the
	# sole at the floor with a knee bend, without moving the collision body.
	for side in 2:
		var target: Transform3D = _avatar._ankles[side].global_transform
		var sole := target * (Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
		var floor_y := _avatar.global_position.y
		# The near-ground boot can be pitched through the floor even
		# when its sole centre clears it. Guard the heel and toe ends.
		var heel := target * Vector3(0.0, -StreetHuman.SOLE_HEIGHT, 0.069)
		var toe := target * Vector3(0.0, -StreetHuman.SOLE_HEIGHT, -0.183)
		var under := floor_y - minf(sole.y, minf(heel.y, toe.y))
		if under > 0.0002:
			target.origin.y += under
			_avatar.hold_jog_shoe(side, target)
		var stance := lerpf(StreetHuman.JOG_STANCE, StreetHuman.STANCE_FRACTION, _pace_weight())
		var phase := fposmod(_stride / _player_cycle() + 0.5 * side, 1.0)
		if _shoe_held[side] and phase < stance * SUPPORT_RELEASE_PHASE:
			continue
		var prior := _pace_prior_shoes[side] * (Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
		# Limit the ground skim during a pace change, not the airborne arc.
		# Unrestrained airborne swinging is what gives a jog its stride.
		var height := maxf(prior.y, sole.y) - floor_y
		var release_skim := 0.0
		if _pace_cut_smoothing and alignment < 0.92:
			# Ease off the ground constraint as the swing rises.
			release_skim = smoothstep(PACE_SKIM_HEIGHT, PACE_TURN_SKIM_EXIT, height)
		else:
			release_skim = float(height > PACE_SKIM_HEIGHT)
		if release_skim >= 1.0:
			continue
		var from := Vector2(prior.x, prior.z)
		var to := Vector2(sole.x, sole.z)
		# Near the short walking stride, keep a releasing sole from
		# skimming ahead. Keep the wider reach allowance during the
		# earlier running part of the blend so a short cap cannot leave
		# the leg stranded behind its reachable arc.
		var near_walk := smoothstep(0.73, 0.99, _relaxed_mix)
		var visible_skate_limit := lerpf(PACE_SOLE_LIMIT, RELAXED_PACE_SOLE_LIMIT, near_walk)
		var limited := from.move_toward(to, visible_skate_limit * delta).lerp(to, release_skim)
		if limited.distance_squared_to(to) <= 0.00000001:
			continue
		var trial := target
		trial.origin.x += limited.x - to.x
		trial.origin.z += limited.y - to.y
		# Never move the torso or the other shoe to support a releasing toe.
		if _avatar.hold_jog_shoe(side, trial):
			continue
		var toe_off := _avatar.jog_support_drop(side, trial)
		if toe_off > 0.0001 and toe_off <= 0.025:
			# A shortening step can lift from the road before it sweeps forward.
			trial.origin.y += toe_off
			if _avatar.hold_jog_shoe(side, trial):
				continue
		# A fast swing can skim the road while the stride shortens.
		# Lift the unplanted shoe without dragging its horizontal target
		# backward and forcing a catch-up jump on the very next tick.
		if not _in_stance[side] and from.distance_to(to) >= 5.4 * delta:
			var early_lift := target
			early_lift.origin.y += 0.014
			if _avatar.hold_jog_shoe(side, early_lift):
				continue
		var lo := 0.0
		var hi := 1.0
		for repeat in 7:
			var mid := (lo + hi) * 0.5
			if _avatar.hold_jog_shoe(side, target.interpolate_with(trial, mid)):
				lo = mid
			else:
				hi = mid

func _keep_jog_contacts(moving_on_ground: bool, alignment: float, jog_strength: float,
		opening_stride: bool, delta: float) -> void:
	if not moving_on_ground or _gait < 0.98:
		_clear_contacts()
		return
	var stance := lerpf(StreetHuman.JOG_STANCE, StreetHuman.STANCE_FRACTION, _pace_weight())
	for side in 2:
		var phase := fposmod(_stride / _player_cycle() + 0.5 * side, 1.0)
		var on_ground := phase < stance
		var nominal := _avatar._ankles[side].global_transform
		if on_ground and not _in_stance[side]:
			_shoe_held[side] = alignment > 0.94
			_planted_shoes[side] = nominal
			if _shoe_held[side] and _pace_recovery > 0.0:
				# Save the visible floor-corrected plant, not a dipped
				# sample that would reappear once pace recovery expires.
				var sole := nominal * (Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
				var under := _avatar.global_position.y - sole.y
				if under > 0.0002:
					_planted_shoes[side].origin.y += under
				if opening_stride:
					_planted_shoes[side] = _opening_pace_plant(side, _planted_shoes[side], delta)
		_in_stance[side] = on_ground
		if not on_ground:
			_shoe_held[side] = false
		elif _shoe_held[side]:
			# Let the foot release into its swing arc at the end of support.
			var release := smoothstep(SUPPORT_RELEASE_PHASE, 1.0, phase / stance)
			var target := _planted_shoes[side].interpolate_with(nominal, release)
			if _pace_recovery > 0.0 and release > 0.0:
				target = _pace_reachable_release(side, nominal, target, release)
			var drop := _avatar.jog_support_drop(side, target)
			if drop > 0.0001 and drop + _cut_dip <= SUPPORT_DIP_BUDGET:
				# Bend into a sharp cut before releasing; the collision body
				# keeps moving immediately at the original speed.
				_cut_dip += drop
				_sample_player_gait(jog_strength)
			if _walk_reverse_time > 0.0:
				var widen := smoothstep(0.0, 0.085, _walk_reverse_age)
				widen *= smoothstep(0.0, 0.065, _walk_reverse_time)
				var early := smoothstep(lerpf(SUPPORT_RELEASE_PHASE, 0.49, widen), 1.0, phase / stance)
				if early > release + 0.002:
					_walk_reverse_release[side] = _planted_shoes[side].interpolate_with(nominal, early)
			if _jog_toe_off_time > 0.0 and alignment < 0.48 and (_held_before_pivot & (1 << side)) != 0:
				var progress := smoothstep(0.35, 1.0, phase / stance)
				if progress > release + 0.0001:
					_jog_toe_off_targets[side] = [_planted_shoes[side].interpolate_with(nominal, progress), progress]
			if not _avatar.hold_jog_shoe(side, target):
				_shoe_held[side] = _avatar.hold_jog_shoe(side, target.interpolate_with(nominal, 0.5))


func _show_air_rejoin(alignment: float) -> void:
	for side in 2:
		if _air_rejoin_side >= 0 and _air_rejoin_side != side:
			continue
		if not _in_stance[side] or _shoe_held[side] or _avatar._cut_display[side] \
				or _avatar._display_heel_side == side:
			continue
		var phase := fposmod(_stride / _player_cycle() + 0.5 * side, 1.0)
		if phase > 0.165 or alignment > 0.70:
			continue
		var prior := _presented_shoes[side]
		var raw := _avatar._shoes[side].global_transform
		var delta := prior.origin - raw.origin
		var edge_jump := maxf((raw * PACE_RELEASE_HEEL).distance_to(prior * PACE_RELEASE_HEEL),
			(raw * PACE_RELEASE_TOE).distance_to(prior * PACE_RELEASE_TOE))
		if _air_rejoin_side < 0 and edge_jump < 0.255:
			continue
		if raw.origin.distance_to(prior.origin) < 0.105:
			continue
		var candidate := raw
		var release := smoothstep(0.0, 0.07, _air_rejoin_time)
		var horizontal := Vector3(delta.x, 0.0, delta.z).limit_length(AIR_REJOIN_MAX_SHIFT * release)
		candidate.origin += horizontal
		var plane := _avatar.global_position.y
		var heel := candidate * PACE_RELEASE_HEEL
		var toe := candidate * PACE_RELEASE_TOE
		var state := get_world_3d().direct_space_state
		var floor_heel := _sole_floor(state, heel, plane)
		var floor_toe := _sole_floor(state, toe, plane)
		if not is_finite(floor_heel) or not is_finite(floor_toe) or absf(floor_heel - floor_toe) > 0.001:
			continue
		candidate.origin.y += maxf(0.0, maxf(floor_heel - heel.y, floor_toe - toe.y))
		var off := _avatar._leg_rig.to_local(candidate.origin) - _avatar._hips[side].position
		var reach := StreetHuman.THIGH + StreetHuman.SHIN - 0.003
		var lift := maxf(0.0, -sqrt(maxf(0.0, reach * reach - off.x * off.x - off.z * off.z)) - off.y)
		if lift > AIR_REJOIN_MAX_LIFT:
			continue
		candidate.origin += _avatar._leg_rig.global_basis.y * lift
		if _avatar.show_cut_releasing_shoe(side, candidate):
			_air_rejoin_side = side
			break


func _show_jog_toe_off() -> void:
	for side in 2:
		var entry = _jog_toe_off_targets[side]
		if entry == null or not _shoe_held[side] or _avatar._cut_display[side]:
			continue
		var pose: Transform3D = entry[0]
		var progress: float = entry[1]
		var heel := pose * PACE_RELEASE_HEEL
		var toe := pose * PACE_RELEASE_TOE
		var floor_y := _avatar.global_position.y
		var state := get_world_3d().direct_space_state
		var heel_floor := _sole_floor(state, heel, floor_y)
		var toe_floor := _sole_floor(state, toe, floor_y)
		if not is_finite(heel_floor) or not is_finite(toe_floor) or absf(heel_floor - toe_floor) > 0.001:
			continue
		pose.origin.y += maxf(0.0, maxf(heel_floor - heel.y, toe_floor - toe.y))
		pose.origin.y += JOG_TOE_OFF_LIFT * 4.0 * progress * (1.0 - progress)
		_avatar.show_cut_releasing_shoe(side, pose)


func _opening_pace_plant(side: int, target: Transform3D, delta: float) -> Transform3D:
	# Capture the contact once, not a trailing position that moves under
	# a planted shoe. Only a nearly grounded sole entering support needs
	# this continuity rule; a normal airborne stride is never shortened.
	var floor_y := _avatar.global_position.y
	var from := _pace_prior_shoes[side] * (Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
	var to := target * (Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
	if maxf(from.y, to.y) > floor_y + 0.018:
		return target
	var xz_from := Vector2(from.x, from.z)
	var xz_to := Vector2(to.x, to.z)
	var limited := xz_from.move_toward(xz_to, 3.35 * delta)
	var pose := target
	pose.origin.x += limited.x - xz_to.x
	pose.origin.z += limited.y - xz_to.y
	var budget := maxf(0.0, SUPPORT_DIP_BUDGET - _cut_dip - 0.001)
	if _avatar.jog_support_drop(side, pose) <= budget:
		return pose
	return target


func _pace_reachable_release(side: int, nominal: Transform3D, target: Transform3D, release: float) -> Transform3D:
	# When a shrinking stride leaves the old plant behind, choose only the
	# release needed to stay within the knee's existing reach allowance.
	# The supporting part of the step (before the release) is unchanged.
	var budget := maxf(0.0, SUPPORT_DIP_BUDGET - _cut_dip - 0.001)
	if _avatar.jog_support_drop(side, target) <= budget:
		return target
	if _avatar.jog_support_drop(side, nominal) > budget:
		return target
	var lo := release
	var hi := 1.0
	for iteration in 8:
		var mid := (lo + hi) * 0.5
		# Reach depends only on the interpolated ankle origin. Keep the
		# full basis interpolation for the returned pose, not every probe.
		var candidate := Transform3D(Basis.IDENTITY, _planted_shoes[side].origin.lerp(nominal.origin, mid))
		if _avatar.jog_support_drop(side, candidate) > budget:
			lo = mid
		else:
			hi = mid
	return _planted_shoes[side].interpolate_with(nominal, hi)

func _contact_index(distance: float) -> int:
	return floori(distance / (_player_cycle() * 0.5))


func ease_exit_camera(delta: float) -> void:
	# Ease back toward the on-foot offset while the door is closing.
	_update_camera(delta, 5.4)


func _update_camera(delta: float, max_camera_speed := INF) -> void:
	var focus := global_position + Vector3.UP * 0.50
	var ideal := global_position + (CAMERA_OFFSET.rotated(Vector3.UP,_city_orbit_yaw) if city_orbit_enabled else CAMERA_OFFSET)
	var eased := _camera.global_position.lerp(ideal, minf(1.0, delta * 8.0))
	if is_finite(max_camera_speed):
		eased = _camera.global_position.move_toward(eased, max_camera_speed * delta)
	_camera.global_position = _camera_clearance.resolve(
		get_world_3d().direct_space_state, focus, ideal, eased, get_rid(), 0.22)
	_camera.look_at(focus)
	var distance_sq := _camera.global_position.distance_squared_to(focus)
	if not _camera_body_hidden and distance_sq < CAMERA_BODY_HIDE_DISTANCE_SQ:
		_camera_body_hidden = true
		_avatar.visible = false
	elif _camera_body_hidden and distance_sq >= CAMERA_BODY_SHOW_DISTANCE_SQ:
		_camera_body_hidden = false
		_avatar.visible = true
