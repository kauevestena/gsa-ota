extends CharacterBody3D

const CameraClearance = preload("res://street/camera_clearance.gd")
const StreetHuman = preload("res://street/street_human.gd")
const TOP_SPEED := 16.0
const REVERSE_SPEED := 4.5
const ACCELERATION := 5.6
const BRAKING := 12.5
const COASTING := 2.6
const SURVEY_MOUNT := Vector3(0, 0.858, 0.42)
const WHEEL_LEFT := Vector3(-0.084, 0.0, -0.046)
const WHEEL_RIGHT := Vector3(0.084, 0.0, -0.046)
const CABIN_ROLL_LIMIT := 0.060
const CABIN_ROLL_PER_LATERAL_ACCEL := 0.016
const CAPTURE_GESTURE_SECONDS := 0.56

var occupied := false:
	set(value):
		occupied = value
		if not value:
			_driver_roll = 0.0
			_capture_gesture_age = CAPTURE_GESTURE_SECONDS
		if _driver != null:
			_driver.visible = value
var body_paint := "#61755b"
var show_survey_mount := true
var speed := 0.0
var steering_yaw_rate := 0.0
var _viewing_rear := false
var _driver: StreetHuman
var _wheel: MeshInstance3D
var _wheel_roll := 0.0
var _driver_roll := 0.0
var _capture_gesture_age := CAPTURE_GESTURE_SECONDS
var _steering_clearance := BoxShape3D.new()
var _brake_lenses := StandardMaterial3D.new()
var _reverse_lenses := StandardMaterial3D.new()

@onready var _camera: Camera3D = $"../Camera"


func _ready() -> void:
	_steering_clearance.size = Vector3(1.73, 0.92, 3.82)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.73, 1.24, 3.82)
	collider.shape = shape
	add_child(collider)
	_brake_lenses.albedo_color = Color("#973d30")
	_brake_lenses.roughness = 0.78
	_brake_lenses.emission = Color("#f1291c")
	_brake_lenses.emission_energy_multiplier = 1.35
	_reverse_lenses.albedo_color = Color("#888578")
	_reverse_lenses.roughness = 0.78
	_reverse_lenses.emission = Color("#eee6ca")
	_reverse_lenses.emission_energy_multiplier = 1.12
	_hull(Vector4(0.79, 1.83, -0.28, 0), Vector4(0.88, 1.91, 0.08, 0), body_paint)
	_hull(Vector4(0.88, 1.91, 0.08, 0), Vector4(0.81, 1.81, 0.28, 0), Color(body_paint).lightened(0.15).to_html(false))
	if show_survey_mount:
		_build_cabin()
	else:
		_hull(Vector4(0.76, 1.22, 0.28, 0.14), Vector4(0.62, 0.87, 0.72, 0.25), "#394a47")
	_body_part(Vector3(0, 0.736, 0.25), Vector3(1.24, 0.075, 1.74), body_paint)
	if show_survey_mount:
		_body_part(Vector3(0, 0.77, 0.42), Vector3(1.29, 0.065, 0.12), "#323b39")
		_body_part(SURVEY_MOUNT, Vector3(0.23, 0.12, 0.17), "#c5b79b")
	_body_part(Vector3(0, -0.03, 1.939), Vector3(0.32, 0.13, 0.02), "#bcb6a3")
	_body_part(Vector3(0, 0.11, -1.91), Vector3(0.74, 0.12, 0.07), "#343b37")
	_body_part(Vector3(0, -0.09, -1.93), Vector3(1.68, 0.15, 0.12), "#777770")
	_body_part(Vector3(0, -0.09, 1.93), Vector3(1.68, 0.15, 0.12), "#777770")
	for side in [-1, 1]:
		_body_part(Vector3(side * 0.859, 0.105, 0), Vector3(0.034, 0.06, 1.55), "#384239")
		_body_part(Vector3(side * 0.826, 0.235, 0.28), Vector3(0.06, 0.035, 0.16), "#2c3331")
		_body_part(Vector3(side * 0.81, 0.35, -0.66), Vector3(0.23, 0.11, 0.15), "#4a594a")
		_body_part(Vector3(side * 0.6, 0.065, -1.93), Vector3(0.37, 0.17, 0.11), "#d8d0a5")
		var lens := _body_part(Vector3(side * 0.66, 0.075, 1.93), Vector3(0.27, 0.17, 0.09), "#973d30")
		lens.name = "LeftBrakeLens" if side < 0 else "RightBrakeLens"
		lens.material_override = _brake_lenses
		var reverse_lens := _body_part(Vector3(side * 0.464, 0.075, 1.93), Vector3(0.102, 0.116, 0.09), "#888578")
		reverse_lens.name = "LeftReverseLens" if side < 0 else "RightReverseLens"
		reverse_lens.material_override = _reverse_lenses
		for axle in [-1.2, 1.2]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.34
			wheel.bottom_radius = 0.34
			wheel.height = 0.24
			wheel.radial_segments = 10
			var tire := _part(Vector3(side * 0.82, -0.28, axle), wheel, "#242624")
			tire.rotation.z = PI / 2


func _build_cabin() -> void:
	# Match the old cabin envelope. Four panes and narrow pillars replace
	# only the opaque presentation mesh on the player's survey car.
	var lower: Array[Vector3] = [
		Vector3(-0.76, 0.278, -1.08), Vector3(0.76, 0.278, -1.08),
		Vector3(0.76, 0.278, 1.36), Vector3(-0.76, 0.278, 1.36)]
	var upper: Array[Vector3] = [
		Vector3(-0.62, 0.726, -0.62), Vector3(0.62, 0.726, -0.62),
		Vector3(0.62, 0.726, 1.12), Vector3(-0.62, 0.726, 1.12)]
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.31, 0.43, 0.41, 0.31)
	glass.roughness = 0.42
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 4:
		var next := (i + 1) % 4
		_window_pane(lower[i], lower[next], upper[next], upper[i], glass, i)
		_cabin_pillar(lower[i], upper[i], 0.050 if i < 2 else 0.074)
		if i % 2 == 1:
			_cabin_pillar(lower[i].lerp(lower[next], 0.48), upper[i].lerp(upper[next], 0.48), 0.058)
	for side in [-1.0, 1.0]:
		_body_part(Vector3(side * 0.32, 0.207, 0.55), Vector3(0.43, 0.39, 0.15), "#424b43")
		_body_part(Vector3(side * 0.32, 0.435, 0.53), Vector3(0.24, 0.14, 0.13), "#444943")
	_body_part(Vector3(0, 0.258, -0.77), Vector3(1.29, 0.105, 0.23), "#333a36")
	var rim := TorusMesh.new()
	rim.inner_radius = 0.084
	rim.outer_radius = 0.108
	rim.rings = 12
	rim.ring_segments = 6
	_wheel = _part(Vector3(-0.32, 0.364, -0.175), rim, "#303632")
	_wheel.rotation.x = deg_to_rad(53.0)
	_wheel.name = "SteeringWheel"
	var dash_mount := Vector3(-0.32, 0.267, -0.666)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.026
	shaft.bottom_radius = 0.036
	shaft.height = dash_mount.distance_to(_wheel.position)
	shaft.radial_segments = 8
	var column := _part(dash_mount.lerp(_wheel.position, 0.5), shaft, "#424944")
	column.name = "SteeringColumn"
	column.basis = Basis(Quaternion(Vector3.UP, (_wheel.position - dash_mount).normalized()))
	var hub := CylinderMesh.new()
	hub.top_radius = 0.034
	hub.bottom_radius = 0.032
	hub.height = 0.030
	hub.radial_segments = 8
	var center := MeshInstance3D.new()
	center.mesh = hub
	center.material_override = _wheel.material_override
	_wheel.add_child(center)
	var bar := BoxMesh.new()
	bar.size = Vector3(0.19, 0.012, 0.024)
	var spoke := MeshInstance3D.new()
	spoke.mesh = bar
	spoke.material_override = _wheel.material_override
	_wheel.add_child(spoke)
	_driver = StreetHuman.new()
	_driver.name = "SeatedSurveyor"
	_driver.surveyor = true
	_driver.jacket = Color("#59624f")
	_driver.position = Vector3(-0.32, -0.472, 0.16)
	_driver.scale = Vector3.ONE * 0.66
	add_child(_driver)
	_update_wheel_pose()
	_driver.visible = occupied


func _window_pane(a: Vector3, b: Vector3, c: Vector3, d: Vector3, material: Material, index: int) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point in [a, b, c, a, c, d]:
		surface.add_vertex(point)
	surface.generate_normals()
	var pane := MeshInstance3D.new()
	pane.name = "CabinPane%d" % index
	pane.mesh = surface.commit()
	pane.material_override = material
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pane)


func _cabin_pillar(lower: Vector3, upper: Vector3, width: float) -> void:
	var post := _body_part((lower + upper) * 0.5, Vector3(width, lower.distance_to(upper), width), body_paint)
	post.basis = Basis(Quaternion(Vector3.UP, (upper - lower).normalized()))


func _physics_process(delta: float) -> void:
	steering_yaw_rate = 0.0
	var heading_before := rotation.y
	if occupied:
		_read_driver(delta)
	else:
		_brake_lenses.emission_enabled = false
	velocity = -transform.basis.z * speed + Vector3.DOWN * 2.0
	move_and_slide()
	for index in get_slide_collision_count():
		if absf(get_slide_collision(index).get_normal().y) < 0.5:
			speed = move_toward(speed, 0.0, BRAKING * delta * 2.0)
	_reverse_lenses.emission_enabled = occupied and speed < -0.05
	if occupied:
		if _driver != null:
			# Steering the wheel at rest or against a wall should not throw
			# the body sideways. React only to actual yaw and travel.
			var forward_speed := get_real_velocity().dot(-global_basis.z)
			var signed_yaw_rate := angle_difference(heading_before, rotation.y) / delta
			var lateral := forward_speed * signed_yaw_rate
			var goal := clampf(-lateral * CABIN_ROLL_PER_LATERAL_ACCEL, -CABIN_ROLL_LIMIT, CABIN_ROLL_LIMIT)
			_driver_roll = move_toward(_driver_roll, goal, delta * 0.45)
			_update_wheel_pose()
			_capture_gesture_age = minf(_capture_gesture_age + delta, CAPTURE_GESTURE_SECONDS)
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
	_brake_lenses.emission_enabled = rate == BRAKING
	speed = move_toward(speed, target, rate * delta)
	var steering := float(Input.is_physical_key_pressed(KEY_A)) - float(Input.is_physical_key_pressed(KEY_D))
	if _driver != null:
		_wheel_roll = move_toward(_wheel_roll, steering, delta * 4.5)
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
			steering_yaw_rate = absf(yaw) / delta


func confirm_saved_exposure() -> void:
	if occupied and _driver != null:
		_capture_gesture_age = 0.0


func _update_wheel_pose() -> void:
	_wheel.basis = Basis(Vector3.RIGHT, deg_to_rad(53.0)) * Basis(Vector3.UP, _wheel_roll * 0.62)
	var gesture := smoothstep(0.0, 0.14, _capture_gesture_age) * \
		(1.0 - smoothstep(0.19, CAPTURE_GESTURE_SECONDS, _capture_gesture_age))
	# A quick glance toward the dash after confirmation, not another input.
	# Release the glance if the player immediately drives away.
	gesture *= 1.0 - smoothstep(0.8, 2.0, absf(speed))
	_driver.seated_at_wheel(_wheel_roll, _wheel.to_global(WHEEL_LEFT), _wheel.to_global(WHEEL_RIGHT),
		_driver_roll, gesture)


func _update_camera(delta: float) -> void:
	var focus := global_position + Vector3.UP * 0.68
	var viewing_rear := Input.is_physical_key_pressed(KEY_R)
	var camera_side := -1.0 if viewing_rear else 1.0
	var offset := transform.basis * Vector3(0, 1.95, 5.8 * camera_side)
	var desired := focus + offset
	var eased := desired
	if viewing_rear == _viewing_rear:
		eased = _camera.global_position.lerp(desired, minf(1.0, delta * 6.0))
	var candidate := CameraClearance.resolve(
		get_world_3d().direct_space_state, focus, desired, eased, get_rid(), 0.24)
	var look_ahead := 1.8 * camera_side if candidate.is_equal_approx(eased) else 0.0
	_viewing_rear = viewing_rear
	_camera.global_position = candidate
	_camera.look_at(focus - transform.basis.z * look_ahead)


func _hull(lower: Vector4, upper: Vector4, color: String) -> void:
	var corners: Array[Vector3] = []
	# Each profile specifies half-width, half-length, height and fore-aft offset.
	for profile in [lower, upper]:
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(Vector3(corner.x * profile.x, profile.z, corner.y * profile.y + profile.w))
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in [[3, 2, 1, 0], [4, 5, 6, 7], [0, 1, 5, 4],
			[1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		mesh.set_smooth_group(-1)
		for index in [0, 1, 2, 0, 2, 3]:
			mesh.add_vertex(corners[face[index]])
	mesh.generate_normals()
	_part(Vector3.ZERO, mesh.commit(), color)


func _body_part(center: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(center, mesh, color)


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
