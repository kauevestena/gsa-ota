extends "res://street/survey_car.gd"

const SPEED := 5.0
const CAR_HEIGHT := 0.67

var route: Curve3D
var start_fraction := 0.0
var _distance := 0.0
var _route_length := 0.0


func _ready() -> void:
	super._ready()
	_route_length = route.get_baked_length()
	_distance = start_fraction * _route_length
	position = _sample(_distance)
	_face(_distance)


func _physics_process(delta: float) -> void:
	var next := fposmod(_distance + SPEED * delta, _route_length)
	var point := _sample(next)
	var tangent := (_sample(_distance + 1.5) - position).normalized()
	if test_move(global_transform, point - position + tangent):
		return
	position = point
	_distance = next
	_face(next)


func _face(distance: float) -> void:
	var heading := _sample(distance + 0.5) - _sample(distance - 0.5)
	rotation.y = atan2(-heading.x, -heading.z)


func _sample(distance: float) -> Vector3:
	var point := route.sample_baked(fposmod(distance, _route_length), true)
	point.y = CAR_HEIGHT
	return point
