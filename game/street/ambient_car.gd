extends "res://street/survey_car.gd"

const VehicleArt = preload("res://street/street_vehicle_art.gd")

const SPEED := 5.0
const CAR_HEIGHT := 0.67

var body_style := VehicleArt.Style.SEDAN
var route: Curve3D
var start_fraction := 0.0
var _distance := 0.0
var _route_length := 0.0
var _wheel_angle := 0.0
var _shell: MeshInstance3D


func _ready() -> void:
	super._ready()
	_route_length = route.get_baked_length()
	_distance = start_fraction * _route_length
	position = _sample(_distance)
	_face(_distance)


func _build_visual() -> void:
	_shell = VehicleArt.new().make_car(body_style, Color(body_paint))
	_shell.name = "TrafficSedan" if body_style == VehicleArt.Style.SEDAN else "TrafficHatchback"
	add_child(_shell)


func _physics_process(delta: float) -> void:
	var next := fposmod(_distance + SPEED * delta, _route_length)
	var point := _sample(next)
	var tangent := (_sample(_distance + 1.5) - position).normalized()
	if test_move(global_transform, point - position + tangent):
		return
	# The route's offset wraps; the accepted world step does not. Measure it
	# before updating the body, and never wind the wheels while blocked.
	var traveled := position.distance_to(point)
	position = point
	if traveled > 0.0:
		_wheel_angle = fposmod(_wheel_angle + traveled / VehicleArt.WHEEL_RADIUS, TAU)
		_shell.set_instance_shader_parameter(&"wheel_basis", Vector2.from_angle(_wheel_angle))
	_distance = next
	_face(next)


func _face(distance: float) -> void:
	var heading := _sample(distance + 0.5) - _sample(distance - 0.5)
	rotation.y = atan2(-heading.x, -heading.z)


func _sample(distance: float) -> Vector3:
	var point := route.sample_baked(fposmod(distance, _route_length), true)
	point.y = CAR_HEIGHT
	return point
