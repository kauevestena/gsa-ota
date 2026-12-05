extends Node3D

var start: Vector3
var finish: Vector3
var pace := 1.3
var phase := 0.0
var jacket := Color("#8a684e")
var trousers := Color("#3e4948")
var skin := Color("#a97e61")

var _distance := 0.0
var _route_length := 0.0
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []


func _ready() -> void:
	_route_length = start.distance_to(finish)
	_distance = phase * _route_length * 2.0
	var cloth := _material(jacket)
	var pants := _material(trousers)
	var face := _material(skin)
	var shoes := _material(trousers.darkened(0.42))
	_box(self, Vector3(0, 1.15, 0), Vector3(0.39, 0.51, 0.23), cloth)
	_box(self, Vector3(0, 1.55, 0), Vector3(0.22, 0.26, 0.21), face)
	_box(self, Vector3(0, 1.665, 0.012), Vector3(0.23, 0.08, 0.23), shoes)
	for side in [-1, 1]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.25, 1.32, 0)
		add_child(arm)
		_box(arm, Vector3(0, -0.18, 0), Vector3(0.12, 0.36, 0.14), cloth)
		_box(arm, Vector3(0, -0.37, 0), Vector3(0.10, 0.09, 0.11), face)
		_arms.append(arm)
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.103, 0.93, 0)
		add_child(leg)
		_box(leg, Vector3(0, -0.41, 0), Vector3(0.16, 0.82, 0.18), pants)
		_box(leg, Vector3(0, -0.84, -0.045), Vector3(0.17, 0.13, 0.25), shoes)
		_legs.append(leg)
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
	for index in _legs.size():
		var stride := sin(_distance * 7.0 + PI * index)
		_legs[index].rotation.x = stride * 0.31
		_arms[index].rotation.x = -stride * 0.26


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material


func _box(parent: Node3D, center: Vector3, size: Vector3, material: StandardMaterial3D) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = material
	part.position = center
	parent.add_child(part)
