extends CharacterBody3D

const FootstepAudio = preload("res://street/footstep_audio.gd")
const WALK_SPEED := 4.5
const CAMERA_OFFSET := Vector3(0, 1.45, 4.0)

@onready var _camera: Camera3D = $"../Camera"
var _avatar := Node3D.new()
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _stride := 0.0
var _capsule := CapsuleShape3D.new()
var _footsteps: FootstepAudio


func _ready() -> void:
	_capsule.height = 1.8
	_capsule.radius = 0.27
	var collision := CollisionShape3D.new()
	collision.shape = _capsule
	add_child(collision)
	add_child(_avatar)
	_build_avatar()
	if DisplayServer.get_name() != "headless":
		_footsteps = FootstepAudio.new()
		_footsteps.position = Vector3.DOWN * 0.8
		add_child(_footsteps)
	_camera.position = position + CAMERA_OFFSET
	_camera.look_at(position + Vector3.UP * 0.45)


func set_riding(riding: bool) -> void:
	set_physics_process(not riding)
	collision_layer = 0 if riding else 1
	visible = not riding
	velocity = Vector3.ZERO
	if _footsteps != null:
		_footsteps.stop()
		_footsteps.reset_stride()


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
	var previous := global_position
	move_and_slide()
	if _footsteps != null and is_on_floor():
		var displacement := global_position - previous
		_footsteps.walk(Vector2(displacement.x, displacement.z).length())
	if movement != Vector3.ZERO:
		_avatar.rotation.y = lerp_angle(_avatar.rotation.y, atan2(-movement.x, -movement.z), minf(1.0, delta * 12.0))
		_stride += delta * 13.0
	var amplitude := 0.50 if movement != Vector3.ZERO else 0.0
	for index in _legs.size():
		var swing := sin(_stride + index * PI) * amplitude
		_legs[index].rotation.x = move_toward(_legs[index].rotation.x, swing, delta * 10.0)
		_arms[index].rotation.x = move_toward(_arms[index].rotation.x, -swing * 0.68, delta * 10.0)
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


func _build_avatar() -> void:
	_box(_avatar, Vector3(0.39, 0.47, 0.25), Vector3(0, 0.17, 0), "#585f51")
	_box(_avatar, Vector3(0.33, 0.15, 0.23), Vector3(0, -0.12, 0), "#3c4549")
	_box(_avatar, Vector3(0.27, 0.035, 0.014), Vector3(0, 0.24, 0.13), "#737969")
	_box(_avatar, Vector3(0.12, 0.12, 0.12), Vector3(0, 0.44, 0), "#9f775d")
	var head := SphereMesh.new()
	head.radial_segments = 8
	head.rings = 4
	head.radius = 0.12
	head.height = 0.29
	_part(_avatar, head, Vector3(0, 0.55, 0), "#a67f61")
	var hair := SphereMesh.new()
	hair.radial_segments = 8
	hair.rings = 3
	hair.radius = 0.122
	hair.height = 0.145
	_part(_avatar, hair, Vector3(0, 0.635, 0.018), "#322b26")
	for side in [-1, 1]:
		_box(_avatar, Vector3(0.025, 0.018, 0.009), Vector3(side * 0.045, 0.565, -0.111), "#362d27")
		var arm := _joint(Vector3(side * 0.23, 0.345, 0))
		_box(arm, Vector3(0.13, 0.39, 0.16), Vector3(0, -0.16, 0), "#596254")
		_box(arm, Vector3(0.088, 0.092, 0.11), Vector3(0, -0.38, 0), "#a67f61")
		_arms.append(arm)

		var leg := _joint(Vector3(side * 0.091, -0.17, 0))
		_box(leg, Vector3(0.16, 0.59, 0.18), Vector3(0, -0.28, 0), "#343d42")
		_box(leg, Vector3(0.163, 0.13, 0.26), Vector3(0, -0.56, -0.05), "#292d2c")
		_legs.append(leg)


func _joint(center: Vector3) -> Node3D:
	var joint := Node3D.new()
	joint.position = center
	_avatar.add_child(joint)
	return joint


func _box(parent: Node3D, size: Vector3, center: Vector3, color: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_part(parent, mesh, center, color)


func _part(parent: Node3D, mesh: Mesh, center: Vector3, color: String) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.roughness = 0.93
	node.material_override = material
	node.position = center
	parent.add_child(node)
