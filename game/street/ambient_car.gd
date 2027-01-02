extends "res://street/survey_car.gd"

const VehicleArt = preload("res://street/street_vehicle_art.gd")

const SPEED := 5.0
const CAR_HEIGHT := 0.67
const CHASSIS_LEAN_LIMIT := 0.028
const CHASSIS_LEAN_PER_ACCEL := 0.012
const CHASSIS_PITCH_LIMIT := 0.028
const FRONT_STEER_LIMIT := 0.17

var body_style := VehicleArt.Style.SEDAN
var taxi_finish := false
var route: Curve3D
var start_fraction := 0.0
var _distance := 0.0
var _route_length := 0.0
var _wheel_angle := 0.0
var _brake_level := 0.0
var _chassis_lean := 0.0
var _chassis_pitch := 0.0
var _suspension_speed := SPEED
var _front_steer := Vector2.ZERO
var _shell: MeshInstance3D
var _turn_side := 0.0
var _turn_clock := 0.0
var _turn_lit := 0.0

# Opt-in ordinary city preview traffic. Depot retains the existing
# route speed and collision behaviour until independently validated.
var city_ground_offset:=0.0
var city_walker:CharacterBody3D
var city_survey_car:CharacterBody3D
var city_route_peers:Array[Node3D]=[]
var _city_speed:=SPEED
var _city_waiting_for_player:=false

static func player_lane_cap(displacement:Vector3,tangent:Vector3,desired:float)->Vector2:
	var forward:=Vector2(tangent.x,tangent.z).normalized()
	var relative:=Vector2(displacement.x,displacement.z)
	var ahead:=relative.dot(forward)
	var lateral:=relative.dot(Vector2(-forward.y,forward.x))
	if ahead>0.0 and ahead<=22.0 and absf(lateral)<=Vector2(1.7,0).x:
		return Vector2(minf(desired,sqrt(10.0*maxf(0.0,ahead-3.5))),1.0 if ahead<=4.0 else 0.0)
	return Vector2(desired,0.0)



func _ready() -> void:
	super._ready()
	_route_length = route.get_baked_length()
	_distance = start_fraction * _route_length
	position = _sample(_distance)
	_face(_distance)


func _build_visual() -> void:
	_shell = VehicleArt.make_fleet_car(body_style, Color(body_paint), taxi_finish)
	_shell.custom_aabb = _shell.mesh.get_aabb().grow(0.09)
	_shell.name = "TrafficSedan" if body_style == VehicleArt.Style.SEDAN else "TrafficHatchback"
	if body_style == VehicleArt.Style.DELIVERY:
		_shell.name = "TrafficDelivery"
		_shell.set_instance_shader_parameter(&"cargo_live_role", true)
		_shell.set_instance_shader_parameter(&"delivery_turn", 0.0)
	elif body_style == VehicleArt.Style.HATCHBACK or body_style == VehicleArt.Style.SEDAN:
		_shell.set_instance_shader_parameter(&"delivery_turn", 0.0)
	_shell.set_instance_shader_parameter(&"traffic_front_cabin", true)
	_shell.set_instance_shader_parameter(&"brake_level", 0.0)
	_shell.set_instance_shader_parameter(&"chassis_pitch_basis", Vector2.RIGHT)
	add_child(_shell)


func _physics_process(delta: float) -> void:
	var speed:=SPEED
	var intended_yield:=false
	var tangent := (_sample(_distance + 1.5) - position).normalized()
	if is_instance_valid(city_walker) and is_instance_valid(city_survey_car):
		var target:Node3D=city_survey_car if city_survey_car.occupied else city_walker
		var cap:=player_lane_cap(target.global_position-global_position,tangent,SPEED)
		# Same-loop cars are ordered by actual baked path distance, so a
		# follower reacts to queued traffic even around a nearby corner.
		for peer in city_route_peers:
			if peer==self or not is_instance_valid(peer):continue
			var gap:=fposmod(float(peer._distance)-_distance,_route_length)
			if gap>0.0 and gap<22.0:cap.x=minf(cap.x,sqrt(10.0*maxf(0.0,gap-5.5)))
		_city_waiting_for_player=cap.y>0.0
		intended_yield=cap.x<SPEED
		_city_speed=move_toward(_city_speed,cap.x,(3.0 if cap.x>_city_speed else 6.5)*delta)
		speed=_city_speed
	var next := fposmod(_distance + speed * delta, _route_length)
	var point := _sample(next)
	_sample_corner_signal(delta,point)
	var blocked := test_move(global_transform, point - position + tangent)
	_set_chassis_pitch(0.0 if blocked else speed, delta)
	var braking:=blocked or intended_yield
	var lamp := move_toward(_brake_level, 1.0 if braking else 0.0, (12.5 if braking else 8.0) * delta)
	if not is_equal_approx(lamp, _brake_level):
		_brake_level = lamp
		_shell.set_instance_shader_parameter(&"brake_level", lamp)
	if blocked:
		if is_instance_valid(city_walker):_city_speed=0.0
		_set_chassis_lean(0.0, delta)
		_set_front_steer(0.0, delta)
		return
	# The route's offset wraps; the accepted world step does not. Measure it
	# before updating the body, and never wind the wheels while blocked.
	var traveled := position.distance_to(point)
	position = point
	if traveled > 0.0:
		_wheel_angle = fposmod(_wheel_angle + traveled / VehicleArt.WHEEL_RADIUS, TAU)
		_shell.set_instance_shader_parameter(&"wheel_basis", Vector2.from_angle(_wheel_angle))
	var previous_heading := rotation.y
	_distance = next
	_face(next)
	var heading_change := angle_difference(previous_heading, rotation.y)
	var lateral := heading_change * traveled / (delta * delta)
	_set_chassis_lean(clampf(-lateral * CHASSIS_LEAN_PER_ACCEL,
		-CHASSIS_LEAN_LIMIT, CHASSIS_LEAN_LIMIT), delta)
	_set_front_steer(clampf(heading_change / traveled, -0.30, 0.30) if traveled > 0.001 else 0.0, delta)


func _sample_corner_signal(delta: float, next_point: Vector3) -> void:
	if body_style != VehicleArt.Style.DELIVERY and body_style != VehicleArt.Style.HATCHBACK and body_style != VehicleArt.Style.SEDAN:
		return
	# Anticipate a turn into a perpendicular street; not the shallow merge
	# where the western route pulls around the survey wagon.
	var side := 0.0
	if absf(next_point.x) > 15.0 and absf(next_point.z) > 20.0:
		var ahead := _sample(_distance + 5.25) - _sample(_distance + 4.25)
		var turn := angle_difference(rotation.y, atan2(-ahead.x, -ahead.z))
		side = -signf(turn) if absf(turn) > 0.41 else 0.0
	if side != _turn_side:
		_turn_side = side
		_turn_clock = 0.0
	var lit := side if fposmod(_turn_clock, 0.72) < 0.40 else 0.0
	_turn_clock += delta
	if lit != _turn_lit:
		_turn_lit = lit
		_shell.set_instance_shader_parameter(&"delivery_turn", lit)


func _set_chassis_lean(target: float, delta: float) -> void:
	if target == 0.0 and _chassis_lean == 0.0 and delta >= 0.0:
		return
	var eased := move_toward(_chassis_lean, target, delta * 0.23)
	if is_equal_approx(eased, _chassis_lean):
		return
	_chassis_lean = eased
	_shell.set_instance_shader_parameter(&"chassis_lean_basis", Vector2.from_angle(_chassis_lean))


func _set_chassis_pitch(accepted_speed: float, delta: float) -> void:
	# Load a little weight onto the nose when real movement is blocked.
	# The suspension catches up even at rest; neither the route nor the tires tilt.
	if _suspension_speed == accepted_speed and _chassis_pitch == 0.0 and delta >= 0.0:
		return
	_suspension_speed = move_toward(_suspension_speed, accepted_speed, delta * 13.5)
	var target := clampf((accepted_speed - _suspension_speed) * 0.012,
		-CHASSIS_PITCH_LIMIT, 0.024)
	var eased := move_toward(_chassis_pitch, target, delta * 0.32)
	if is_equal_approx(eased, _chassis_pitch):
		return
	_chassis_pitch = eased
	_shell.set_instance_shader_parameter(&"chassis_pitch_basis", Vector2.from_angle(eased))


func _set_front_steer(curvature: float, delta: float) -> void:
	# Two axle angles; the inside tire takes the tighter part of the turn.
	# The envelope is deliberately small so the stock wheel arches still fit.
	if curvature == 0.0 and _front_steer == Vector2.ZERO and delta >= 0.0:
		return
	var left := atan2(2.4 * curvature, 1.0 - 0.846 * curvature)
	var right := atan2(2.4 * curvature, 1.0 + 0.846 * curvature)
	var bounded := Vector2(left, right).clamp(-Vector2.ONE * FRONT_STEER_LIMIT, Vector2.ONE * FRONT_STEER_LIMIT)
	var next := _front_steer.move_toward(bounded, delta * 2.1)
	if next.is_equal_approx(_front_steer):
		return
	_front_steer = next
	var left_basis := Vector2.from_angle(next.x)
	var right_basis := Vector2.from_angle(next.y)
	_shell.set_instance_shader_parameter(&"front_steer_basis",
		Vector4(left_basis.x, left_basis.y, right_basis.x, right_basis.y))


func _face(distance: float) -> void:
	var heading := _sample(distance + 0.5) - _sample(distance - 0.5)
	rotation.y = atan2(-heading.x, -heading.z)


func _sample(distance: float) -> Vector3:
	var point := route.sample_baked(fposmod(distance, _route_length), true)
	point.y = CAR_HEIGHT + city_ground_offset
	return point
