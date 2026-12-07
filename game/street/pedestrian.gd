extends Node3D

const StreetHuman = preload("res://street/street_human.gd")
const EASE_SECONDS := 0.56
const GLANCE_RANGE := 3.4
const GLANCE_CONE := deg_to_rad(76.0)
const GLANCE_LIMIT := deg_to_rad(32.0)
const YIELD_LOOKAHEAD := 1.48
const YIELD_HALF_WIDTH := 0.48
const YIELD_MIN_GAP := 0.70
const YIELD_RATE_CHANGE := 3.8
const YIELD_PHASE_MARGIN := 0.012
const ACK_DELAY := 0.18
const ACK_DURATION := 0.54
const ACK_REARM := 0.34

var _elapsed := 0.0
var _rest_clock := 0.0
var _travel_time := 0.0
var _ease_time := 0.0
var _walk_speed := 0.0
var _turn_time := 0.0
var _yield_mark := -1.0
var _yield_rate := 1.0

var start: Vector3
var finish: Vector3
var pace := 1.3
var phase := 0.0
var jacket := Color("#8a684e")
var trousers := Color("#3e4948")
var skin := Color("#a97e61")
var variant := 0
var attention_target: CharacterBody3D

var _glance_time := 0.0
var _glance_yaw := 0.0
var _eye_yaw := 0.0
var _notice_expression := 0.0
var _noticed := false
var _ack_wait := 0.0
var _ack_clear := 0.0
var _ack_time := -1.0
var _ack_pitch := 0.0
var _ack_spent := false

var _route_length := 0.0
var _avatar := StreetHuman.new()


func _ready() -> void:
	_route_length = start.distance_to(finish)
	_walk_speed = maxf(0.01, pace)
	var nominal_time := _route_length / _walk_speed
	_ease_time = minf(EASE_SECONDS, nominal_time * 0.42)
	_travel_time = nominal_time + _ease_time
	_turn_time = 0.62 + float(variant % 4) * 0.065
	# Authored phases still describe each character's starting point along
	# the walk, not along the two new endpoint animation intervals.
	var seed := fposmod(phase, 1.0) * 2.0
	var prior_leg := _travel_time + _turn_time if seed >= 1.0 else 0.0
	_elapsed = prior_leg + _time_at_distance(fposmod(seed, 1.0) * _route_length)
	_avatar.name = "StreetHuman"
	_avatar.jacket = jacket
	_avatar.trousers = trousers
	_avatar.skin = skin
	_avatar.variant = variant
	_avatar.hair = Color(["#332b28", "#42362f", "#6a4b37", "#342c28", "#514335"][variant % 5])
	_avatar.scale = Vector3.ONE * [0.99, 0.96, 1.01, 1.03, 0.96][variant % 5]
	add_child(_avatar)
	_sample_pose(_elapsed)


func _process(delta: float) -> void:
	_rest_clock += delta
	var half_cycle := _travel_time + _turn_time
	_update_yield_mark(half_cycle)
	if _yield_mark >= 0.0:
		var remaining := maxf(0.0, _yield_mark - _elapsed)
		var braking_zone := 0.5 / YIELD_RATE_CHANGE
		var cruise := minf(delta, maxf(0.0, remaining - braking_zone))
		remaining -= cruise
		_yield_rate = minf(1.0, sqrt(2.0 * YIELD_RATE_CHANGE * remaining))
		if cruise < delta:
			# Integrate the constant slowdown, including a frame that
			# reaches the braking zone or stops partway through.
			_yield_rate = maxf(0.0, _yield_rate - YIELD_RATE_CHANGE * (delta - cruise))
			remaining = _yield_rate * _yield_rate / (2.0 * YIELD_RATE_CHANGE)
		_elapsed = _yield_mark - remaining
	else:
		_yield_rate = move_toward(_yield_rate, 1.0, delta * YIELD_RATE_CHANGE)
		_elapsed = fposmod(_elapsed + delta * _yield_rate, 2.0 * half_cycle)
	_sample_pose(_elapsed, _yield_rate)


func _update_yield_mark(half_cycle: float) -> void:
	if _route_length < 1.0 or not is_instance_valid(attention_target) or \
			not attention_target.visible or attention_target.collision_layer == 0:
		_yield_mark = -1.0
		return
	var offset := attention_target.global_position - global_position
	if absf(offset.y - 0.90) > 0.24 or offset.length_squared() > 5.0:
		_yield_mark = -1.0
		return
	offset.y = 0.0
	var heading := -global_basis.z
	var ahead := offset.dot(heading)
	var side := absf(offset.dot(global_basis.x))
	var leg_time := fposmod(_elapsed, half_cycle)
	if _yield_mark >= 0.0:
		# A wider release lane avoids oscillation at the edge of the path.
		if side > 0.70 or ahead < 0.15 or ahead > 1.80:
			_yield_mark = -1.0
		return
	if leg_time >= _travel_time or side > YIELD_HALF_WIDTH or \
			ahead < YIELD_MIN_GAP or ahead > YIELD_LOOKAHEAD:
		return
	var speed := attention_target.get_real_velocity()
	if Vector2(speed.x, speed.z).length_squared() > 0.14:
		return
	var current_walked := _distance_at_time(leg_time)
	# Choose the last reachable two-shoe support before the buffer.
	# Freezing a normal step half way through would leave a shoe in midair.
	for sample in range(18, 79):
		var delay := sample / 120.0
		var time := leg_time + delay
		if time >= _travel_time:
			break
		var walked := _distance_at_time(time)
		if walked - current_walked > ahead - YIELD_MIN_GAP:
			break
		var gait := _avatar.route_gait(walked, _route_length)
		var phase := fposmod(gait.x, 0.5)
		if gait.y > 0.0 and phase > YIELD_PHASE_MARGIN and \
				phase < StreetHuman.STANCE_FRACTION - 0.5 - YIELD_PHASE_MARGIN:
			_yield_mark = _elapsed + delay



func _physics_process(delta: float) -> void:
	var yaw := 0.0
	var nearby := false
	var eye := global_position + Vector3.UP * 1.60
	var target_eye := Vector3.ZERO
	if is_instance_valid(attention_target) and attention_target.visible:
		target_eye = attention_target.global_position + Vector3.UP * 0.65
		if eye.distance_squared_to(target_eye) <= GLANCE_RANGE * GLANCE_RANGE:
			var offset := global_basis.inverse() * (target_eye - eye)
			yaw = atan2(-offset.x, -offset.z)
			nearby = Vector2(offset.x, offset.z).length_squared() >= 0.16 and absf(yaw) < GLANCE_CONE
	var held := _yield_mark >= 0.0 and _yield_rate < 0.005
	var visible := false
	if nearby and (not _noticed or _glance_time > 0.0 or (held and (not _ack_spent or _ack_time >= 0.0))):
		var ray := PhysicsRayQueryParameters3D.create(eye, target_eye)
		ray.exclude = [attention_target.get_rid()]
		visible = get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	if not nearby:
		_noticed = false
	if not visible:
		_glance_time = 0.0
	elif not _noticed:
		_noticed = true
		_glance_time = 0.82 + float(variant % 3) * 0.10
	_update_wait_ack(delta, held, visible)
	# Maintain eye contact for one quiet acknowledgment, not the entire wait.
	var attending := _glance_time > 0.0 or _ack_time >= 0.0
	var target_yaw := clampf(yaw * 0.72, -GLANCE_LIMIT, GLANCE_LIMIT) if attending else 0.0
	_glance_yaw = move_toward(_glance_yaw, target_yaw, delta * (2.5 if attending else 1.8))
	# The eyes acquire the visible target faster than the head, then track
	# only the residual angle as the head catches up. Release both on loss.
	var eye_target := clampf(yaw - _glance_yaw, -StreetHuman.EYE_YAW_LIMIT, StreetHuman.EYE_YAW_LIMIT) \
		if attending else 0.0
	_eye_yaw = move_toward(_eye_yaw, eye_target, delta * 12.0)
	# Startle is too strong for an ordinary sidewalk encounter. Lift a brow
	# on first notice, then let the expression settle before sight moves on.
	var reaction := smoothstep(0.35, 0.68, _glance_time) if visible else 0.0
	_notice_expression = move_toward(_notice_expression, reaction, delta * (5.5 if reaction > _notice_expression else 3.0))
	_avatar.look_sideways(_glance_yaw, _eye_yaw, _notice_expression)
	_glance_time = maxf(0.0, _glance_time - delta)


func _update_wait_ack(delta: float, held: bool, visible: bool) -> void:
	if not held:
		_ack_clear = minf(ACK_REARM, _ack_clear + delta)
		if _ack_clear >= ACK_REARM:
			_ack_spent = false
	else:
		_ack_clear = 0.0
	if not held or not visible:
		_ack_wait = 0.0
		_ack_time = -1.0
	elif not _ack_spent:
		_ack_wait += delta
		if _ack_wait >= ACK_DELAY:
			_ack_spent = true
			_ack_time = 0.0
	var pitch := 0.0
	if _ack_time >= 0.0:
		_ack_time += delta
		if _ack_time >= ACK_DURATION:
			_ack_time = -1.0
		else:
			var arc := sin(PI * _ack_time / ACK_DURATION)
			pitch = -deg_to_rad(7.0 + float(variant % 3) * 0.65) * arc * arc
	_ack_pitch = move_toward(_ack_pitch, pitch, delta * 1.8)


func _sample_pose(elapsed: float, travel_rate := 1.0) -> void:
	var heading := atan2(start.x - finish.x, start.z - finish.z)
	if _route_length <= 0.001:
		position = start
		_avatar.stride(0.0, 0.0, 0.0)
		_avatar.rest(_rest_clock, 1.0)
		return
	var half_cycle := _travel_time + _turn_time
	var time := fposmod(elapsed, 2.0 * half_cycle)
	var return_leg := time >= half_cycle
	var leg_time := fposmod(time, half_cycle)
	var turn_start := finish if not return_leg else start
	var leg_heading := heading + (PI if return_leg else 0.0)
	if leg_time >= _travel_time:
		var pivot := (leg_time - _travel_time) / _turn_time
		position = turn_start
		rotation.y = leg_heading + PI * smoothstep(0.0, 1.0, pivot)
		_turn_feet(pivot, leg_heading, return_leg)
		return
	var edge_time := minf(leg_time, _travel_time - leg_time)
	var speed_ratio := clampf(edge_time / _ease_time, 0.0, 1.0) * travel_rate
	var walked := _distance_at_time(leg_time)
	var fraction := walked / _route_length
	position = finish.lerp(start, fraction) if return_leg else start.lerp(finish, fraction)
	rotation.y = leg_heading
	_avatar.walk(walked, speed_ratio, _route_length)
	_avatar.rest(_rest_clock, 1.0 - speed_ratio, _ack_pitch)


# Three alternating steps keep one whole sole on the sidewalk as the
# body turns. Placements are sampled in world space from either route end,
# so dropped render frames never accumulate foot drift.
func _turn_feet(pivot: float, heading: float, return_leg: bool) -> void:
	var first := (variant + int(return_leg)) % 2
	var step := mini(floori(pivot * 3.0), 2)
	var cycle := pivot * 3.0 - step
	var swing := smoothstep(0.0, 1.0, cycle)
	var load := pow(sin(PI * cycle), 2.0)
	var lift := 0.066 * load
	var angles: Array[float] = [0.0, 0.0]
	var heights: Array[float] = [0.0, 0.0]
	match step:
		0:
			angles[first] = PI * 0.5 * swing
			heights[first] = lift
		1:
			angles[first] = PI * 0.5
			angles[1 - first] = PI * swing
			heights[1 - first] = lift
		2:
			angles[first] = PI * 0.5 * (1.0 + swing)
			angles[1 - first] = PI
			heights[first] = lift
	var parent := get_parent_node_3d()
	var frame := parent.global_transform if parent != null else Transform3D.IDENTITY
	var soles: Array[Transform3D] = []
	for side in 2:
		var basis_at := Basis(Vector3.UP, heading + angles[side])
		var hip := _avatar._hips[side].position
		var ankle_at := Vector3(hip.x, StreetHuman.SOLE_HEIGHT + heights[side], hip.z)
		soles.append(frame * Transform3D(basis_at, position + basis_at * (ankle_at * _avatar.scale.x)))
	var support := first if step == 1 else 1 - first
	_avatar.turn_steps(pivot, soles[0], soles[1], support, load)
	_avatar.rest(_rest_clock, 1.0 - sin(PI * pivot))


func _distance_at_time(leg_time: float) -> float:
	var edge_time := minf(leg_time, _travel_time - leg_time)
	if edge_time < _ease_time:
		var eased := _walk_speed * edge_time * edge_time / (2.0 * _ease_time)
		return eased if leg_time < _ease_time else _route_length - eased
	return (leg_time - _ease_time * 0.5) * _walk_speed


func _time_at_distance(distance: float) -> float:
	var ramp := _walk_speed * _ease_time * 0.5
	if distance < ramp:
		return sqrt(2.0 * _ease_time * distance / _walk_speed)
	if distance > _route_length - ramp:
		return _travel_time - sqrt(2.0 * _ease_time * (_route_length - distance) / _walk_speed)
	return distance / _walk_speed + _ease_time * 0.5
