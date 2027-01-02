extends Node3D

const StreetHuman = preload("res://street/street_human.gd")
const EASE_SECONDS := 0.56
const GLANCE_RANGE := 3.4
const GLANCE_CONE := deg_to_rad(76.0)
const GLANCE_LIMIT := deg_to_rad(32.0)
const GLANCE_CHEST_LIMIT := deg_to_rad(8.0)
const YIELD_LOOKAHEAD := 1.48
const YIELD_HALF_WIDTH := 0.48
const YIELD_MIN_GAP := 0.70
const YIELD_RATE_CHANGE := 3.8
const YIELD_PHASE_MARGIN := 0.012
const ACK_DELAY := 0.18
const ACK_DURATION := 0.54
const ACK_REARM := 0.34
const CORNER_EYE_LEAD := 0.70
const CORNER_HEAD_LEAD := 0.52
const CORNER_HEAD_LIMIT := deg_to_rad(25.0)
const CORNER_RADIUS := 0.50
const CORNER_SPEED_RAMP := 0.20

# Uniform size keeps the planted-limb solver coherent. The commuter is
# shorter and the broad dock resident a little taller; routes do not scale.
const RESIDENT_STATURE := [0.99, 0.92, 1.055, 1.03, 0.96]

var _elapsed := 0.0
var _rest_clock := 0.0
var _wait_shift := 0.0
var _wait_side := 0.0
var _walk_speed := 0.0
var _yield_mark := -1.0
var _yield_at_corner := false
var _yield_rate := 1.0

var start: Vector3
var finish: Vector3
var waypoints := PackedVector3Array()
var pace := 1.3
var phase := 0.0
# Authored visit stop at the final itinerary endpoint (zero for existing residents).
var endpoint_pause := 0.0
var jacket := Color("#8a684e")
var trousers := Color("#3e4948")
var skin := Color("#a97e61")
var variant := 0
var attention_target: CharacterBody3D
# Opt-in city-only render pose budget. Route, yielding, awareness
# and physical state still advance every step outside the view.
var city_pose_camera: Camera3D

var _glance_ray: PhysicsRayQueryParameters3D
var _glance_target_rid := RID()
var _glance_time := 0.0
var _glance_yaw := 0.0
var _glance_chest := 0.0
var _turn_head_yaw := 0.0
var _turn_eye_yaw := 0.0
var _eye_yaw := 0.0
var _notice_expression := 0.0
var _noticed := false
var _ack_wait := 0.0
var _ack_clear := 0.0
var _ack_time := -1.0
var _ack_pitch := 0.0
var _ack_smile := 0.0
var _ack_spent := false

class WalkLeg:
	var start: Vector3
	var finish: Vector3
	var length: float
	var heading: float
	var starts_at: float
	var turn_angle: float
	var corner_radius: float
	var travel_time: float
	var ease_time: float
	var turn_time: float
	var arrival_pause: float = 0.0
	var corner_center: Vector3
	var corner_start_offset: Vector3
	var corner_exit: Vector3
	var corner_outgoing: Vector3
	var corner_samples := PackedVector3Array()

	func _init(from: Vector3, to: Vector3, speed: float, clock: float) -> void:
		start = from
		finish = to
		length = from.distance_to(to)
		heading = atan2(from.x - to.x, from.z - to.z)
		starts_at = clock
		var nominal := length / speed
		ease_time = minf(EASE_SECONDS, nominal * 0.42)
		travel_time = nominal + ease_time


var _legs: Array[WalkLeg] = []
var _cycle := 0.0
var _avatar := StreetHuman.new()


func _build_route() -> void:
	var points := PackedVector3Array([start])
	for mark in waypoints:
		if not points[-1].is_equal_approx(mark):
			points.append(mark)
	if not points[-1].is_equal_approx(finish):
		points.append(finish)
	if points.size() < 2:
		return
	# Build a closed out-and-back itinerary. Intermediate corners have
	# signed turns; keep the established turn direction at dead ends.
	for index in range(points.size() - 2, 0, -1):
		points.append(points[index])
	var angles: Array[float] = []
	var radii: Array[float] = []
	var trims: Array[float] = []
	for i in points.size():
		var here := points[i]
		var prior := points[posmod(i - 1, points.size())]
		var next := points[(i + 1) % points.size()]
		var incoming := atan2(prior.x - here.x, prior.z - here.z)
		var outgoing := atan2(here.x - next.x, here.z - next.z)
		var angle := PI if prior == next else angle_difference(incoming, outgoing)
		var magnitude := absf(angle)
		var trim := 0.0
		var radius := 0.0
		if magnitude >= deg_to_rad(30.0) and magnitude <= deg_to_rad(125.0):
			var tangent_factor := tan(magnitude * 0.5)
			trim = minf(CORNER_RADIUS * tangent_factor, 0.24 * minf(prior.distance_to(here), next.distance_to(here)))
			radius = trim / tangent_factor
		angles.append(angle)
		radii.append(radius)
		trims.append(trim)
	var itinerary_length := 0.0
	var pivot_duration := 0.62 + float(variant % 4) * 0.065
	for index in points.size():
		var next := (index + 1) % points.size()
		var direction := points[index].direction_to(points[next])
		var from := points[index] + direction * trims[index]
		var to := points[next] - direction * trims[next]
		var leg := WalkLeg.new(from, to, _walk_speed, _cycle)
		leg.turn_angle = angles[next]
		if endpoint_pause>0.0 and points[next].is_equal_approx(finish):leg.arrival_pause=endpoint_pause
		leg.corner_radius = radii[next]
		leg.turn_time = pivot_duration * (0.75 + 0.25 * absf(leg.turn_angle) / PI)
		# The arc's peak pace cannot exceed this resident's straight walk.
		if leg.corner_radius > 0.0:
			var metres := leg.corner_radius * absf(leg.turn_angle)
			leg.turn_time = maxf(leg.turn_time, metres / (_walk_speed * (1.0 - CORNER_SPEED_RAMP)))
			# Same authored arc samples needed whenever a passerby might
			# block this corner. Draw and route use the same immutable center.
			var ahead := Vector3.FORWARD.rotated(Vector3.UP, leg.heading)
			leg.corner_center = leg.finish + Vector3.UP.cross(ahead) * (signf(leg.turn_angle) * leg.corner_radius)
			leg.corner_start_offset = leg.finish - leg.corner_center
		leg.corner_exit = _turn_path(leg, 1.0)
		leg.corner_outgoing = Vector3.FORWARD.rotated(Vector3.UP, leg.heading + leg.turn_angle)
		for sample in 12:
			leg.corner_samples.append(_turn_path(leg, sample / 12.0))
		_legs.append(leg)
		_cycle += leg.travel_time + leg.turn_time + leg.arrival_pause
		itinerary_length += leg.length
	# Authored phases are distances along the itinerary, excluding turn time.
	var distance := fposmod(phase, 1.0) * itinerary_length
	for leg in _legs:
		if distance < leg.length:
			_elapsed = leg.starts_at + _time_at_distance(leg, distance)
			break
		distance -= leg.length


func _active_leg(time: float) -> int:
	for index in range(_legs.size() - 1, 0, -1):
		if time >= _legs[index].starts_at:
			return index
	return 0


func _ready() -> void:
	_walk_speed = maxf(0.01, pace)
	_build_route()
	_avatar.name = "StreetHuman"
	_avatar.jacket = jacket
	_avatar.trousers = trousers
	_avatar.skin = skin
	_avatar.variant = variant
	_avatar.hair = Color(["#332b28", "#42362f", "#6a4b37", "#342c28", "#514335"][variant % 5])
	_avatar.scale = Vector3.ONE * RESIDENT_STATURE[variant % 5]
	add_child(_avatar)
	_sample_pose(_elapsed)


func _city_pose_visible() -> bool:
	if not is_instance_valid(city_pose_camera) or not city_pose_camera.current:
		return true
	var camera := city_pose_camera
	var rel := global_position - camera.global_position
	# The 120 m near budget exceeds the existing directional shadow
	# reach, preserving every nearby pose and close interaction even
	# when a character happens to be just beyond the screen edge.
	if rel.length_squared() <= 120.0 * 120.0:
		return true
	var basis := camera.global_basis
	var depth := rel.dot(-basis.z)
	if depth < -4.0 or depth > camera.far + 4.0:
		return false
	# Conservative screen margin for every rig extremity. For a non-
	# perspective review camera, skip this optimization entirely.
	if camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return true
	var rect := camera.get_viewport().get_visible_rect().size
	if rect.x <= 0.0 or rect.y <= 0.0:
		return true
	var tan_fov := tan(deg_to_rad(camera.fov * 0.5))
	var horizontal := tan_fov * rect.x / rect.y
	var vertical := tan_fov
	if camera.keep_aspect == Camera3D.KEEP_WIDTH:
		horizontal = tan_fov
		vertical = tan_fov * rect.y / rect.x
	return absf(rel.dot(basis.x)) <= maxf(0.0,depth) * horizontal + 4.0 \
		and absf(rel.dot(basis.y)) <= maxf(0.0,depth) * vertical + 4.0


func _process(delta: float) -> void:
	_rest_clock += delta
	var pose_visible := _city_pose_visible()
	if _legs.is_empty():
		_sample_pose(0.0,1.0,pose_visible)
		return
	_update_yield_mark(_legs[_active_leg(_elapsed)])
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
		_elapsed = fposmod(_elapsed + delta * _yield_rate, _cycle)
	var wait_load := 0.0
	if _yield_mark >= 0.0:
		wait_load = 1.0 - smoothstep(0.02, 0.34, _yield_rate)
	if _wait_shift <= 0.0 and wait_load > 0.0:
		# Choose once per wait. Never switch supporting sides mid-release.
		_wait_side = _avatar.trailing_foot_side()
	_wait_shift = move_toward(_wait_shift, wait_load, delta * (2.6 if wait_load > _wait_shift else 5.0))
	if pose_visible and variant == 3:
		_avatar.clear_curved_walk_arm()
	_sample_pose(_elapsed, _yield_rate, pose_visible)
	if pose_visible and variant == 3:
		var waiting := 1.0 - smoothstep(0.02, 0.34, _yield_rate)
		if _ack_smile * waiting > 0.04:
			_avatar.acknowledge_track_wait(_ack_smile * waiting)
		else:
			_display_curved_walk_arm()


func _display_curved_walk_arm() -> void:
	var slot := _active_leg(_elapsed)
	var leg := _legs[slot]
	var on_leg := _elapsed - leg.starts_at
	var until := leg.travel_time + leg.arrival_pause - on_leg
	var balance := 0.0
	var body_bank := 0.0
	var turn_angle := leg.turn_angle
	if leg.corner_radius > 0.0 and until <= 0.32:
		if until >= 0.0:
			balance = 0.55 * (1.0 - smoothstep(0.0, 0.32, until))
		else:
			var arc := clampf(-until / leg.turn_time, 0.0, 1.0)
			body_bank = sin(PI * arc) * sin(PI * arc)
			balance = 0.55 + 0.45 * body_bank
	elif on_leg < 0.32:
		var last := _legs[posmod(slot - 1, _legs.size())]
		if last.corner_radius > 0.0:
			turn_angle = last.turn_angle
			balance = 0.55 * (1.0 - smoothstep(0.0, 0.32, on_leg))
	if balance <= 0.0:
		return
	# One arm opens a little on the outside of a real moving curb bend.
	# Avoid widening into a person; never influence the path or feet.
	if is_instance_valid(attention_target) and attention_target.visible:
		var player := attention_target.global_position - global_position
		var clearance := smoothstep(1.20, 1.75, Vector2(player.x, player.z).length())
		balance *= clearance
		body_bank *= clearance
	var walking := smoothstep(0.42, 0.86, _yield_rate)
	_avatar.display_track_corner_bank(body_bank * walking * signf(turn_angle))
	_avatar.show_curved_walk_arm(balance * walking, 1 if turn_angle > 0.0 else 0)


func _update_yield_mark(leg: WalkLeg) -> void:
	if leg.length < 1.0 or not is_instance_valid(attention_target) or \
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
	var leg_time := _elapsed - leg.starts_at
	if _yield_mark >= 0.0:
		# Only a corner hold uses the parent's route frame; straight
		# release and rejected encounters never consume this coordinate.
		var off_route := side > 0.70
		if _yield_at_corner:
			var target := global_position + offset
			var parent := get_parent_node_3d()
			if parent != null:
				target = parent.to_local(target)
			off_route = _corner_route_distance(leg, target, 0.65) < 0.0
		if off_route or ahead < 0.15 or ahead > 1.80:
			_yield_mark = -1.0
		return
	if leg_time >= leg.travel_time or ahead < 0.15:
		return
	var speed := attention_target.get_real_velocity()
	if Vector2(speed.x, speed.z).length_squared() > 0.14:
		return
	var current_walked := _distance_at_time(leg, leg_time)
	var distance_to_corner := leg.length - current_walked
	var corner_distance := -1.0
	var target := Vector3.ZERO
	if distance_to_corner < YIELD_LOOKAHEAD and leg.corner_radius > 0.0:
		target = global_position + offset
		var parent := get_parent_node_3d()
		if parent != null:
			target = parent.to_local(target)
		corner_distance = _corner_route_distance(leg, target, YIELD_HALF_WIDTH)
	var corner_block := corner_distance >= 0.0 and distance_to_corner + corner_distance <= YIELD_LOOKAHEAD
	corner_block = corner_block and offset.length() >= YIELD_MIN_GAP
	if not corner_block and (side > YIELD_HALF_WIDTH or ahead < YIELD_MIN_GAP or ahead > YIELD_LOOKAHEAD):
		return
	# Choose the last reachable two-shoe support before the buffer.
	# Freezing a normal step half way through would leave a shoe in midair.
	for sample in range(18, 79):
		var delay := sample / 120.0
		var time := leg_time + delay
		if time >= leg.travel_time:
			break
		var walked := _distance_at_time(leg, time)
		if corner_block:
			# The next leg can be across our shoulder instead of straight
			# ahead. Keep a real distance buffer before the entering arc.
			var stop := leg.start.lerp(leg.finish, walked / leg.length)
			if stop.distance_to(target) < YIELD_MIN_GAP:
				break
		elif walked - current_walked > ahead - YIELD_MIN_GAP:
			break
		var gait := _avatar.route_gait(walked, leg.length)
		var phase := fposmod(gait.x, 0.5)
		if gait.y > 0.0 and phase > YIELD_PHASE_MARGIN and \
				phase < StreetHuman.STANCE_FRACTION - 0.5 - YIELD_PHASE_MARGIN:
			_yield_mark = _elapsed + delay
			_yield_at_corner = corner_block


# Find the nearest point on an approaching arc or just beyond its exit.
# This runs only for a nearby stationary player and an actual rounded bend.
func _corner_route_distance(leg: WalkLeg, target: Vector3, tolerance: float) -> float:
	var arc_length := leg.corner_radius * absf(leg.turn_angle)
	var exit := leg.corner_exit
	var outgoing := leg.corner_outgoing
	var onward := clampf((target - exit).dot(outgoing), 0.0, 0.65)
	var best := target.distance_squared_to(exit + outgoing * onward)
	var distance := arc_length + onward
	for slot in range(12):
		var fraction := slot / 12.0
		var gap := target.distance_squared_to(leg.corner_samples[slot])
		if gap < best:
			best = gap
			distance = fraction * arc_length
	return distance if best <= tolerance * tolerance else -1.0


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
		visible = _attention_ray_clear(eye, target_eye, attention_target.get_rid())
	if not nearby:
		_noticed = false
	if not visible:
		_glance_time = 0.0
	elif not _noticed:
		_noticed = true
		_glance_time = _glance_duration()
	_update_wait_ack(delta, held, visible)
	# Maintain eye contact for one quiet acknowledgment, not the entire wait.
	var attending := _glance_time > 0.0 or _ack_time >= 0.0
	var corner := _corner_look() if not attending and _yield_mark < 0.0 else Vector2.ZERO
	var target_yaw := clampf(yaw * 0.72, -GLANCE_LIMIT, GLANCE_LIMIT) if attending else corner.x
	_glance_yaw = move_toward(_glance_yaw, target_yaw, delta * (2.5 if attending or corner.x != 0.0 else 1.8))
	# The eyes acquire the target faster than the head, then track only
	# the residual angle as the head and eventually the body catch up.
	var gaze := yaw if attending else corner.y
	var eye_target := clampf(gaze - _glance_yaw, -StreetHuman.EYE_YAW_LIMIT, StreetHuman.EYE_YAW_LIMIT) \
		if attending or corner.y != 0.0 else 0.0
	_eye_yaw = move_toward(_eye_yaw, eye_target, delta * 12.0)
	# Startle is too strong for an ordinary sidewalk encounter. Lift a brow
	# on first notice, then let the expression settle before sight moves on.
	var reaction := smoothstep(0.35, 0.68, _glance_time) if visible else 0.0
	_notice_expression = move_toward(_notice_expression, reaction, delta * (5.5 if reaction > _notice_expression else 3.0))
	# A small shoulder turn arrives only after the face has acquired a
	# visible passerby. It doesn't steer the route or disturb a planted shoe.
	var chest_target := clampf(_glance_yaw * 0.30, -GLANCE_CHEST_LIMIT, GLANCE_CHEST_LIMIT) \
		if attending and visible and _glance_time < _glance_duration() - 0.13 else 0.0
	_glance_chest = move_toward(_glance_chest, chest_target, delta * 0.95)
	# Keep the return glance out of the attention state: a visitor
	# appearing partway through the turn must not inherit its chest twist.
	if variant == 3:
		var returning := _track_return_look() if not attending and _yield_mark < 0.0 else Vector2.ZERO
		var head_rate := 5.0 if attending else 2.5
		_turn_head_yaw = move_toward(_turn_head_yaw, returning.x, delta * head_rate)
		var residual := returning.y - _turn_head_yaw if returning.y != 0.0 else 0.0
		_turn_eye_yaw = move_toward(_turn_eye_yaw, residual, delta * 12.0)
	if _city_pose_visible():
		_avatar.look_sideways(_display_gaze_yaw() - _avatar.applied_glance_chest,
			clampf(_eye_yaw + _turn_eye_yaw, -StreetHuman.EYE_YAW_LIMIT, StreetHuman.EYE_YAW_LIMIT), _notice_expression)
	_glance_time = maxf(0.0, _glance_time - delta)


# Reuse only a private query descriptor, never its result. The current
# endpoints and excluded visitor RID remain authoritative on every query.
func _attention_ray_clear(eye: Vector3, target_eye: Vector3, target_rid: RID) -> bool:
	if _glance_ray == null:
		_glance_ray = PhysicsRayQueryParameters3D.create(eye, target_eye)
		_glance_target_rid = target_rid
		_glance_ray.exclude = [target_rid]
	else:
		_glance_ray.from = eye
		_glance_ray.to = target_eye
	if _glance_target_rid != target_rid:
		_glance_target_rid = target_rid
		_glance_ray.exclude = [target_rid]
	return get_world_3d().direct_space_state.intersect_ray(_glance_ray).is_empty()


func _display_gaze_yaw() -> float:
	return clampf(_glance_yaw + _turn_head_yaw, -GLANCE_LIMIT, GLANCE_LIMIT) if variant == 3 else _glance_yaw


func _track_return_look() -> Vector2:
	if _legs.is_empty():
		return Vector2.ZERO
	var leg := _legs[_active_leg(_elapsed)]
	if leg.corner_radius > 0.0 or absf(leg.turn_angle) <= deg_to_rad(165.0):
		return Vector2.ZERO
	# The eyes sight the exit first. The head follows the first change
	# of support rather than trying to complete the turn before the feet.
	var pivot := clampf((_elapsed - leg.starts_at - leg.travel_time - leg.arrival_pause) / leg.turn_time, 0.0, 1.0)
	var eyes := smoothstep(0.015, 0.22, pivot) * (1.0 - smoothstep(0.29, 0.53, pivot))
	var head := smoothstep(0.09, 0.32, pivot) * (1.0 - smoothstep(0.36, 0.61, pivot))
	return Vector2(deg_to_rad(18.0) * head, deg_to_rad(32.0) * eyes) * signf(leg.turn_angle)


func _glance_duration() -> float:
	return 0.82 + float(variant % 3) * 0.10


func _corner_look() -> Vector2:
	if _legs.is_empty():
		return Vector2.ZERO
	var leg := _legs[_active_leg(_elapsed)]
	var angle := absf(leg.turn_angle)
	var until := leg.starts_at + leg.travel_time + leg.arrival_pause - _elapsed
	if variant == 0 and leg.corner_radius <= 0.0 and angle > deg_to_rad(165.0):
		# The older resident locates the return path just before stepping,
		# then lets their torso and feet finish the turn. Visitor gaze
		# and path yielding remain authoritative.
		var pivot := clampf(-until / leg.turn_time, 0.0, 1.0)
		var release := 1.0 - smoothstep(0.12, 0.57, pivot)
		var head := (1.0 - smoothstep(0.0, 0.29, until)) * release
		var focus := (1.0 - smoothstep(0.06, 0.40, until)) * release
		return Vector2(deg_to_rad(22.0) * head, deg_to_rad(32.0) * focus) * signf(leg.turn_angle)
	if variant == 1 and leg.corner_radius <= 0.0 and angle > deg_to_rad(165.0):
		# Look along the return path before the bag carrier's first step.
		# Keep this a small eye-led check; the strap hand and both planted
		# soles still use the normal turn, and visitors take priority.
		var pivot := clampf(-until / leg.turn_time, 0.0, 1.0)
		var fade := 1.0 - smoothstep(0.19, 0.55, pivot)
		var eyes := (1.0 - smoothstep(0.015, 0.30, until)) * fade
		var head := (1.0 - smoothstep(-0.02, 0.18, until)) * fade
		return Vector2(deg_to_rad(18.0) * head, deg_to_rad(28.0) * eyes) * signf(leg.turn_angle)
	if variant == 2 and leg.corner_radius <= 0.0 and angle > deg_to_rad(165.0):
		# The dock worker briefly looks into the first part of a
		# planted U-turn, without trying to look over the far shoulder
		# before the body moves. Let the eyes lead the head and return
		# both by the final step. A nearby person still takes priority.
		var pivot := clampf(-until / leg.turn_time, 0.0, 1.0)
		if pivot <= 0.05 or pivot >= 0.71:
			return Vector2.ZERO
		var eye_arc := sin(PI * smoothstep(0.05, 0.63, pivot))
		var eye_fade := 1.0 - smoothstep(0.60, 0.65, pivot)
		var head_arc := sin(PI * smoothstep(0.13, 0.71, pivot))
		return Vector2(deg_to_rad(23.0) * head_arc, deg_to_rad(33.0) * eye_arc * eye_fade) * signf(leg.turn_angle)
	# The quilted-vest resident checks the return while shifting weight.
	# Unlike the early work-coat check, the head follows the first step.
	if variant == 4 and leg.corner_radius <= 0.0 and angle > deg_to_rad(165.0):
		var pivot := clampf(-until / leg.turn_time, 0.0, 1.0)
		var fade := 1.0 - smoothstep(0.24, 0.62, pivot)
		var eyes := (1.0 - smoothstep(0.0, 0.15, until)) * fade
		var head := smoothstep(0.04, 0.24, pivot) * fade
		return Vector2(deg_to_rad(20.0) * head, deg_to_rad(26.0) * eyes) * signf(leg.turn_angle)
	# Other ordinary dead-end turns don't look over a shoulder.
	if angle < deg_to_rad(30.0) or angle > deg_to_rad(125.0):
		return Vector2.ZERO
	if until >= CORNER_EYE_LEAD:
		return Vector2.ZERO
	var turn := _turn_progress(leg, clampf(-until / leg.turn_time, 0.0, 1.0))
	var remaining := angle * (1.0 - turn)
	var facing := signf(leg.turn_angle)
	var head := minf(CORNER_HEAD_LIMIT, remaining * 0.52) * (1.0 - smoothstep(0.03, CORNER_HEAD_LEAD, until))
	var focus := minf(deg_to_rad(38.0), remaining) * (1.0 - smoothstep(0.23, CORNER_EYE_LEAD, until))
	return Vector2(head, focus) * facing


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
	var smile := 0.0
	if _ack_time >= 0.0:
		_ack_time += delta
		if _ack_time >= ACK_DURATION:
			_ack_time = -1.0
		else:
			var arc := sin(PI * _ack_time / ACK_DURATION)
			pitch = -deg_to_rad(7.0 + float(variant % 3) * 0.65) * arc * arc
			smile = arc * arc
	_ack_pitch = move_toward(_ack_pitch, pitch, delta * 1.8)
	_ack_smile = move_toward(_ack_smile, smile, delta * 6.5)
	_avatar.set_wait_smile(_ack_smile)


func _sample_pose(elapsed: float, travel_rate := 1.0, render_pose := true) -> void:
	if _legs.is_empty():
		position = start
		if not render_pose:return
		_avatar.stride(0.0, 0.0, 0.0)
		_avatar.rest(_rest_clock, 1.0)
		_avatar.turn_chest_for_glance(_glance_chest, _display_gaze_yaw())
		return
	var time := fposmod(elapsed, _cycle)
	var index := _active_leg(time)
	var leg := _legs[index]
	var leg_time := time - leg.starts_at
	if leg_time >= leg.travel_time + leg.arrival_pause:
		var pivot := clampf((leg_time - leg.travel_time - leg.arrival_pause) / leg.turn_time, 0.0, 1.0)
		var progress := _turn_progress(leg, pivot)
		position = _turn_path(leg, progress)
		rotation.y = leg.heading + leg.turn_angle * progress
		if not render_pose:return
		_turn_feet(pivot, leg, index)
		return
	# Hold the normal two-foot endpoint pose during an authored arrival pause.
	leg_time=minf(leg_time,leg.travel_time)
	var edge_time := minf(leg_time, leg.travel_time - leg_time)
	var speed_ratio := clampf(edge_time / leg.ease_time, 0.0, 1.0) * travel_rate
	var walked := _distance_at_time(leg, leg_time)
	position = leg.start.lerp(leg.finish, walked / leg.length)
	rotation.y = leg.heading
	if not render_pose:return
	# A commuter can steady the strap while yielding. Ordinary endpoint
	# stops have travel rate 1 and keep their own pose and handoff.
	var strap_pause := 1.0 - smoothstep(0.12, 0.94, travel_rate) if variant == 1 else 0.0
	_avatar.walk(walked, speed_ratio, leg.length, strap_pause)
	# The dock worker inclines his head slightly toward the visitor when
	# making room. The same acknowledgment eases back out with his nod.
	var ack_roll := 0.0
	if _avatar.outfit_id == "dock worker" and _ack_smile > 0.0:
		ack_roll = deg_to_rad(9.0) * clampf(_glance_yaw / 0.38, -1.0, 1.0) * _ack_smile
	_avatar.rest(_rest_clock, 1.0 - speed_ratio, _ack_pitch, ack_roll)
	_avatar.balance_walking_head(speed_ratio)
	if _wait_shift > 0.0001:
		_avatar.settle_wait(_wait_shift, _wait_side)
	# Reuse one acknowledgment envelope. Applying another fade from
	# route speed makes the hand snap back if the visitor steps aside.
	if _ack_smile > 0.0:
		_avatar.offer_sidewalk_space(_ack_smile)
	_avatar.turn_chest_for_glance(_glance_chest, _display_gaze_yaw())
	if variant == 1 and _ack_smile > 0.04:
		var steady := (1.0 - smoothstep(0.12, 0.62, travel_rate))
		_avatar.acknowledge_commuter_space(_ack_smile * steady)


func _turn_progress(leg: WalkLeg, time: float) -> float:
	if leg.corner_radius <= 0.0:
		return smoothstep(0.0, 1.0, time)
	# Acceleration ramps bring the arc smoothly to both of the shortened
	# straight legs. Between them, distance runs linearly with time.
	var edge := minf(time, 1.0 - time)
	var scale := 1.0 / (1.0 - CORNER_SPEED_RAMP)
	if edge < CORNER_SPEED_RAMP:
		var distance := edge * edge * scale / (2.0 * CORNER_SPEED_RAMP)
		return distance if time < 0.5 else 1.0 - distance
	return scale * (time - 0.5 * CORNER_SPEED_RAMP)


func _turn_path(leg: WalkLeg, progress: float) -> Vector3:
	if leg.corner_radius <= 0.0:
		return leg.finish
	return leg.corner_center + leg.corner_start_offset.rotated(Vector3.UP, leg.turn_angle * progress)


# Three alternating steps keep one whole sole on the sidewalk as the
# body turns. Placements are sampled in world space from either route end,
# so dropped render frames never accumulate foot drift.
func _turn_feet(pivot: float, leg: WalkLeg, leg_index: int) -> void:
	var angle := leg.turn_angle
	var first := (variant + leg_index) % 2
	var step := mini(floori(pivot * 3.0), 2)
	var cycle := pivot * 3.0 - step
	var swing := smoothstep(0.0, 1.0, cycle)
	var load := pow(sin(PI * cycle), 2.0)
	var lift := 0.066 * load
	var angles: Array[float] = [0.0, 0.0]
	var heights: Array[float] = [0.0, 0.0]
	match step:
		0:
			angles[first] = angle * 0.5 * swing
			heights[first] = lift
		1:
			angles[first] = angle * 0.5
			angles[1 - first] = angle * swing
			heights[1 - first] = lift
		2:
			angles[first] = angle * 0.5 * (1.0 + swing)
			angles[1 - first] = angle
			heights[first] = lift
	var parent := get_parent_node_3d()
	var frame := parent.global_transform if parent != null else Transform3D.IDENTITY
	var soles: Array[Transform3D] = []
	for side in 2:
		var basis_at := Basis(Vector3.UP, leg.heading + angles[side])
		var hip := _avatar._hips[side].position
		var ankle_at := Vector3(hip.x, StreetHuman.SOLE_HEIGHT + heights[side], hip.z)
		var arc := angles[side] / angle if absf(angle) > 0.0001 else 0.0
		var foot_origin := _turn_path(leg, arc) + basis_at * (ankle_at * _avatar.scale.x)
		soles.append(frame * Transform3D(basis_at, foot_origin))
	var support := first if step == 1 else 1 - first
	_avatar.turn_steps(pivot, soles[0], soles[1], support, load, leg.corner_radius > 0.0)
	_avatar.rest(_rest_clock, 1.0 - sin(PI * pivot))
	_avatar.turn_chest_for_glance(_glance_chest, _display_gaze_yaw())
	if variant == 0 and support == 1 and leg.corner_radius <= 0.0 and absf(angle) > deg_to_rad(165.0):
		var free := 1.0 - smoothstep(0.03, 0.20, absf(_glance_chest))
		_avatar.display_work_jacket_turn_release(pivot, signf(angle), free * load)
	if variant == 2 and leg.corner_radius <= 0.0 and absf(angle) > deg_to_rad(165.0):
		var free := 1.0 - smoothstep(0.008, 0.10, absf(_glance_chest))
		_avatar.display_dock_turn_weight(pivot, signf(angle) * free, _glance_yaw)
	if variant == 4 and leg.corner_radius <= 0.0:
		# Make room for the ordinary eye-led glance without snapping the
		# shoulders back on the first frame a passerby comes into range.
		var attention := maxf(absf(_eye_yaw), absf(_glance_yaw))
		_avatar.display_quilted_turn_lead(pivot, signf(angle) * (1.0 - smoothstep(0.018, 0.15, attention)))


func _distance_at_time(leg: WalkLeg, leg_time: float) -> float:
	var edge_time := minf(leg_time, leg.travel_time - leg_time)
	if edge_time < leg.ease_time:
		var eased := _walk_speed * edge_time * edge_time / (2.0 * leg.ease_time)
		return eased if leg_time < leg.ease_time else leg.length - eased
	return (leg_time - leg.ease_time * 0.5) * _walk_speed


func _time_at_distance(leg: WalkLeg, distance: float) -> float:
	var ramp := _walk_speed * leg.ease_time * 0.5
	if distance < ramp:
		return sqrt(2.0 * leg.ease_time * distance / _walk_speed)
	if distance > leg.length - ramp:
		return leg.travel_time - sqrt(2.0 * leg.ease_time * (leg.length - distance) / _walk_speed)
	return distance / _walk_speed + leg.ease_time * 0.5
