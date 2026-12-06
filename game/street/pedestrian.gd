extends Node3D

const StreetHuman = preload("res://street/street_human.gd")

var start: Vector3
var finish: Vector3
var pace := 1.3
var phase := 0.0
var jacket := Color("#8a684e")
var trousers := Color("#3e4948")
var skin := Color("#a97e61")
var variant := 0

var _distance := 0.0
var _route_length := 0.0
var _avatar := StreetHuman.new()


func _ready() -> void:
	_route_length = start.distance_to(finish)
	_distance = phase * _route_length * 2.0
	_avatar.name = "StreetHuman"
	_avatar.jacket = jacket
	_avatar.trousers = trousers
	_avatar.skin = skin
	_avatar.variant = variant
	_avatar.hair = Color(["#332b28", "#42362f", "#6a4b37", "#342c28", "#514335"][variant % 5])
	_avatar.scale = Vector3.ONE * [0.99, 0.96, 1.01, 1.03, 0.96][variant % 5]
	add_child(_avatar)
	_update_pose(0.0)


func _process(delta: float) -> void:
	_update_pose(delta)


func _update_pose(delta: float) -> void:
	var forward := finish - start
	_distance = fposmod(_distance + delta * pace, 2.0 * _route_length)
	var outbound := _distance < _route_length
	var fraction := 1.0 - absf(1.0 - _distance / _route_length)
	position = start.lerp(finish, fraction)
	var heading := atan2(-forward.x, -forward.z) + (0.0 if outbound else PI)
	rotation.y = lerp_angle(rotation.y, heading, clampf(delta * 9.0 if delta > 0.0 else 1.0, 0.0, 1.0))
	_avatar.stride(_distance * 7.0, 1.0, 0.32)
