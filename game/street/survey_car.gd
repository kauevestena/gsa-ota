extends CharacterBody3D

const TOP_SPEED := 16.0
const REVERSE_SPEED := 4.5
const ACCELERATION := 5.6
const BRAKING := 12.5
const COASTING := 2.6

var occupied := false
var speed := 0.0
var _steering_clearance := BoxShape3D.new()

@onready var _camera: Camera3D = $"../Camera"


func _ready() -> void:
	_steering_clearance.size = Vector3(1.73, 0.92, 3.82)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.73, 1.24, 3.82)
	collider.shape = shape
	add_child(collider)
	_body_part(Vector3(0, -0.02, 0), Vector3(1.73, 0.57, 3.82), "#798973")
	_body_part(Vector3(0, 0.43, 0.28), Vector3(1.56, 0.42, 1.81), "#334441")
	_body_part(Vector3(0, 0.665, 0.38), Vector3(1.59, 0.11, 1.62), "#798973")
	_body_part(Vector3(0, -0.09, -1.93), Vector3(1.68, 0.15, 0.12), "#777770")
	_body_part(Vector3(0, -0.09, 1.93), Vector3(1.68, 0.15, 0.12), "#777770")
	for side in [-1, 1]:
		_body_part(Vector3(side * 0.6, 0.065, -1.93), Vector3(0.37, 0.17, 0.11), "#d8d0a5")
		_body_part(Vector3(side * 0.66, 0.075, 1.93), Vector3(0.27, 0.17, 0.09), "#973d30")
		for axle in [-1.2, 1.2]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.34
			wheel.bottom_radius = 0.34
			wheel.height = 0.24
			wheel.radial_segments = 10
			var tire := _part(Vector3(side * 0.82, -0.28, axle), wheel, "#242624")
			tire.rotation.z = PI / 2


func _physics_process(delta: float) -> void:
	if occupied:
		_read_driver(delta)
	velocity = -transform.basis.z * speed + Vector3.DOWN * 2.0
	move_and_slide()
	for index in get_slide_collision_count():
		if absf(get_slide_collision(index).get_normal().y) < 0.5:
			speed = move_toward(speed, 0.0, BRAKING * delta * 2.0)
	if occupied:
		_update_camera(delta)


func _read_driver(delta: float) -> void:
	var throttle := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var target := throttle * (TOP_SPEED if throttle >= 0 else REVERSE_SPEED)
	var rate := ACCELERATION
	if Input.is_physical_key_pressed(KEY_SPACE):
		target = 0.0
		rate = BRAKING
	elif is_zero_approx(throttle):
		rate = COASTING
	elif signf(speed) != signf(throttle) and not is_zero_approx(speed):
		target = 0.0
		rate = BRAKING
	speed = move_toward(speed, target, rate * delta)
	var steering := float(Input.is_physical_key_pressed(KEY_A)) - float(Input.is_physical_key_pressed(KEY_D))
	var steering_response := clampf(absf(speed) / 2.8, 0.0, 1.0)
	var steering_rate := lerpf(1.65, 0.85, clampf(absf(speed) / TOP_SPEED, 0.0, 1.0))
	var yaw := steering * steering_response * steering_rate * signf(speed) * delta
	if not is_zero_approx(yaw):
		# Sweep a conservative perimeter when rotating in close quarters.
		var wall_check := PhysicsShapeQueryParameters3D.new()
		wall_check.shape = _steering_clearance
		wall_check.transform = Transform3D(Basis(Vector3.UP, rotation.y + yaw), global_position)
		wall_check.exclude = [get_rid()]
		if get_world_3d().direct_space_state.intersect_shape(wall_check, 1).is_empty():
			rotation.y += yaw


func _update_camera(delta: float) -> void:
	var focus := global_position + Vector3.UP * 0.68
	var offset := transform.basis * Vector3(0, 1.95, 5.8)
	var desired := focus + offset
	var query := PhysicsRayQueryParameters3D.create(focus, desired, 1, [get_rid()])
	var wall := get_world_3d().direct_space_state.intersect_ray(query)
	if wall.is_empty():
		_camera.global_position = _camera.global_position.lerp(desired, minf(1.0, delta * 6.0))
	else:
		_camera.global_position = wall.position + wall.normal * 0.24
	_camera.look_at(focus - transform.basis.z * (1.8 if wall.is_empty() else 0.0))


func _body_part(center: Vector3, size: Vector3, color: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_part(center, mesh, color)


func _part(center: Vector3, mesh: Mesh, color: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.position = center
	part.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.roughness = 0.78
	part.material_override = material
	add_child(part)
	return part
