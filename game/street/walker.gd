extends CharacterBody3D

const WALK_SPEED := 4.5
const CAMERA_OFFSET := Vector3(0, 1.45, 4.0)

@onready var _camera: Camera3D = $"../Camera"
var _avatar := Node3D.new()
var _legs: Array[MeshInstance3D] = []
var _stride := 0.0
var _capsule := CapsuleShape3D.new()


func _ready() -> void:
	_capsule.height = 1.8
	_capsule.radius = 0.27
	var collision := CollisionShape3D.new()
	collision.shape = _capsule
	add_child(collision)
	add_child(_avatar)
	_part(Vector3(0.42, 0.55, 0.27), Vector3(0, 0.13, 0), "#5b665a")
	_part(Vector3(0.24, 0.28, 0.24), Vector3(0, 0.56, 0), "#a67f61")
	for side in [-1, 1]:
		_part(Vector3(0.13, 0.48, 0.17), Vector3(side * 0.28, 0.12, 0), "#596254")
		_legs.append(_part(Vector3(0.18, 0.65, 0.2), Vector3(side * 0.115, -0.45, 0), "#343d42"))
	_camera.position = position + CAMERA_OFFSET
	_camera.look_at(position + Vector3.UP * 0.45)


func set_riding(riding: bool) -> void:
	set_physics_process(not riding)
	collision_layer = 0 if riding else 1
	visible = not riding
	velocity = Vector3.ZERO


func try_exit_at(target: Vector3, vehicle: RID) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _capsule
	query.transform = Transform3D(Basis.IDENTITY, target)
	query.exclude = [vehicle, get_rid()]
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return false
	position = target
	set_riding(false)
	_camera.position = position + CAMERA_OFFSET
	return true


func _physics_process(delta: float) -> void:
	var movement := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		0.0,
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	).normalized()
	velocity.x = movement.x * WALK_SPEED
	velocity.z = movement.z * WALK_SPEED
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
	if movement != Vector3.ZERO:
		_avatar.rotation.y = lerp_angle(_avatar.rotation.y, atan2(-movement.x, -movement.z), minf(1.0, delta * 12.0))
		_stride += delta * 13.0
	var amplitude := 0.50 if movement != Vector3.ZERO else 0.0
	for index in _legs.size():
		_legs[index].rotation.x = move_toward(_legs[index].rotation.x, sin(_stride + index * PI) * amplitude, delta * 10.0)
	_update_camera(delta)


func _update_camera(delta: float) -> void:
	var focus := position + Vector3.UP * 0.50
	var desired := position + CAMERA_OFFSET
	var ray := PhysicsRayQueryParameters3D.create(focus, desired, 1, [get_rid()])
	var obstruction := get_world_3d().direct_space_state.intersect_ray(ray)
	if not obstruction.is_empty():
		desired = obstruction.position + obstruction.normal * 0.22
		_camera.position = desired
	else:
		_camera.position = _camera.position.lerp(desired, minf(1.0, delta * 8.0))
	_camera.look_at(focus)


func _part(size: Vector3, center: Vector3, color: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	node.material_override = material
	node.position = center
	_avatar.add_child(node)
	return node
