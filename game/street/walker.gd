extends CharacterBody3D

const StreetHuman = preload("res://street/street_human.gd")
const FootstepAudio = preload("res://street/footstep_audio.gd")
const CameraClearance = preload("res://street/camera_clearance.gd")
const WALK_SPEED := 4.5
const CAMERA_OFFSET := Vector3(0, 1.45, 4.0)

@onready var _camera: Camera3D = $"../Camera"
var _avatar := StreetHuman.new()
var _gait := 0.0
var _stride := 0.0
var _rest_clock := 0.0
var _capsule := CapsuleShape3D.new()
var _footsteps: FootstepAudio


func _ready() -> void:
	_capsule.height = 1.8
	_capsule.radius = 0.27
	var collision := CollisionShape3D.new()
	collision.shape = _capsule
	add_child(collision)
	_avatar.name = "StreetHuman"
	_avatar.surveyor = true
	_avatar.position.y = -0.90
	add_child(_avatar)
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
	if riding:
		_gait = 0.0
		_rest_clock = 0.0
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
	_camera.global_position = global_position + CAMERA_OFFSET
	_update_camera(0.0)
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
	var displacement := global_position - previous
	var ground_step := Vector2(displacement.x, displacement.z).length()
	if _footsteps != null and is_on_floor():
		_footsteps.walk(ground_step)
	if movement != Vector3.ZERO:
		_avatar.rotation.y = lerp_angle(_avatar.rotation.y, atan2(-movement.x, -movement.z), minf(1.0, delta * 12.0))
	var walking := ground_step > 0.003
	if walking:
		_stride += 13.0 * ground_step / WALK_SPEED
	_gait = move_toward(_gait, float(walking), delta * 8.0)
	_avatar.stride(_stride, _gait, 0.48)
	_rest_clock += delta
	_avatar.rest(_rest_clock, 1.0 - _gait if is_on_floor() else 0.0)
	_update_camera(delta)


func _update_camera(delta: float) -> void:
	var focus := global_position + Vector3.UP * 0.50
	var ideal := global_position + CAMERA_OFFSET
	var eased := _camera.global_position.lerp(ideal, minf(1.0, delta * 8.0))
	_camera.global_position = CameraClearance.resolve(
		get_world_3d().direct_space_state, focus, ideal, eased, get_rid(), 0.22)
	_camera.look_at(focus)
