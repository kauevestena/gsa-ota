extends Node3D
## Original low-poly bicycle and rider, for the isolated Park Sprint preview.
## Visual transforms never feed back into the sprint physics or scoring.

const Human = preload("res://street/street_human.gd")
const WHEEL_RADIUS := 0.348
const CRANK_CENTER := Vector3(0.0, 0.348, 0.0)
const CRANK_RADIUS := 0.126
const PEDAL_BREADTH := 0.125
const SADDLE_Y := 0.952

var _rider: Node3D
var _hen_head: Node3D
var _front := Node3D.new()
var _wheels: Array[Node3D] = []
var _pedals: Array[Node3D] = []
var _grips: Array[Node3D] = []
var _frame := _paint(Color("#329389"))
var _steel := _paint(Color("#aaa492"))
var _rubber := _paint(Color("#292c29"))
var _saddle := _paint(Color("#53493c"))


func _ready() -> void:
	var rear := Vector3(0.0, WHEEL_RADIUS, 0.555)
	var front := Vector3(0.0, WHEEL_RADIUS, -0.575)
	var seat_joint := Vector3(0.0, 0.812, 0.225)
	var steering_joint := Vector3(0.0, 0.795, -0.445)
	for segment in [[rear, CRANK_CENTER], [rear, seat_joint], [CRANK_CENTER, seat_joint],
			[CRANK_CENTER, steering_joint], [seat_joint, steering_joint],
			[seat_joint, Vector3(0.0, SADDLE_Y - 0.035, 0.156)]]:
		_tube(self, segment[0], segment[1], 0.019, _frame)
	var saddle := _box(self, Vector3(0.169, 0.050, 0.244), Vector3(0, SADDLE_Y - 0.023, 0.158), _saddle)
	saddle.rotation.x = -0.075
	add_child(_front)
	_front.position = steering_joint
	var front_hub := front - steering_joint
	for side: float in [-1.0, 1.0]:
		_tube(_front, Vector3(side * 0.056, -0.024, 0), front_hub + Vector3(side * 0.055, 0, 0), 0.014, _steel)
	var bars := Vector3(0, 0.246, -0.020)
	_tube(_front, Vector3.ZERO, bars, 0.020, _steel)
	for side: float in [-1.0, 1.0]:
		var grip := Node3D.new()
		_front.add_child(grip)
		grip.position = bars + Vector3(side * 0.232, 0.045, 0.074)
		_tube(_front, bars, grip.position, 0.014, _steel)
		_tube(_front, grip.position + Vector3(side * 0.053, 0, 0),
			grip.position - Vector3(side * 0.020, 0, 0), 0.022, _rubber)
		_grips.append(grip)
	var rear_wheel := _wheel(self, rear)
	var front_wheel := _wheel(_front, front_hub)
	_wheels.assign([rear_wheel, front_wheel])
	for side: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.position = CRANK_CENTER
		_tube(pivot, Vector3(side * 0.082, 0, 0),
			Vector3(side * 0.082, -CRANK_RADIUS, 0), 0.016, _steel)
		var pedal := Node3D.new()
		pivot.add_child(pedal)
		pedal.position = Vector3(side * PEDAL_BREADTH, -CRANK_RADIUS, 0)
		_box(pedal, Vector3(0.112, 0.016, 0.067), Vector3.ZERO, _rubber)
		_pedals.append(pedal)
	_build_cargo()
	_rider = Human.new()
	_rider.surveyor = true
	_rider.position = Vector3(0, SADDLE_Y - Human.HIP_HEIGHT, 0.148)
	add_child(_rider)
	pose(0.0, 0.0, 0.0)


func pose(distance: float, steer: float, display_bank: float) -> bool:
	rotation.z = clampf(display_bank, -0.53, 0.53)
	_front.rotation.y = clampf(steer, -1.0, 1.0) * 0.26
	_hen_head.rotation.z = -rotation.z
	for wheel: Node3D in _wheels:
		wheel.rotation.x = -fposmod(distance / WHEEL_RADIUS, TAU)
	var cycle := -fposmod(distance / 2.42, TAU)
	var soles: Array[Transform3D] = []
	for side in 2:
		var pedal := _pedals[side]
		var pivot := pedal.get_parent_node_3d()
		pivot.rotation.x = cycle + PI * side
		pedal.rotation.x = -pivot.rotation.x + 0.12 * sin(pivot.rotation.x)
		var local_boot := Vector3(0, Human.SOLE_HEIGHT + 0.008, 0.058)
		soles.append(Transform3D(pedal.global_basis, pedal.to_global(local_boot)))
	# The quiet torso starts over the saddle. The existing visual-only
	# two-link solvers keep the hands and soles attached to the frame.
	_rider.seated_at_wheel(steer, _grips[0].global_position, _grips[1].global_position,
		0.0, 0.0, 0.0, false)
	var pivot := Vector3.UP * Human.HIP_HEIGHT
	var anchor: Vector3 = _rider._body.transform * pivot
	_rider._body.rotation.x = -0.31
	_rider._body.rotation.z = -0.36 * rotation.z
	_rider._body.position = anchor - _rider._body.basis * pivot
	_rider._head_pivot.rotation.x = 0.22
	_rider._head_pivot.rotation.z = -0.20 * rotation.z
	_rider._fit_waist()
	_rider._fit_neck()
	for side in 2:
		_rider._reach_arm(side, _grips[side].global_position)
	var left: bool = _rider.lift_boarding_boot(0, soles[0])
	var right: bool = _rider.lift_boarding_boot(1, soles[1])
	return left and right


# The original bicycle carries Gimbalina on an oak shelf over the front
# wheel. Represent her plumage, crest and survey camera with separate
# rounded pieces; don't attach the physical scoring state to the model.
func _build_cargo() -> void:
	var oak := _paint(Color("#bc8e58"))
	var rack := Node3D.new()
	add_child(rack)
	rack.position = Vector3(0.0, 0.75, -0.78)
	_box(rack, Vector3(0.49, 0.040, 0.40), Vector3.ZERO, oak)
	for side: float in [-1.0, 1.0]:
		_tube(self, Vector3(side * 0.05, 0.50, -0.48),
			rack.position + Vector3(side * 0.16, -0.03, -0.12), 0.011, _steel)
		_box(rack, Vector3(0.024, 0.073, 0.40), Vector3(side * 0.23, 0.043, 0), oak)
		_box(rack, Vector3(0.49, 0.057, 0.022), Vector3(0, 0.045, side * 0.20), oak)
	var feathers := _paint(Color("#ece3cd"))
	var wing := _paint(Color("#cdbba0"))
	var beak := _paint(Color("#ce9749"))
	var comb := _paint(Color("#b83830"))
	var lens := _paint(Color("#617b80"))
	_round(rack, Vector3(0.0, 0.140, 0.009), Vector3(0.145, 0.115, 0.163), feathers)
	var tail := _round(rack, Vector3(0.0, 0.227, 0.143), Vector3(0.081, 0.084, 0.101), wing)
	tail.rotation.x = -0.40
	for side: float in [-1.0, 1.0]:
		var folded := _round(rack, Vector3(side * 0.112, 0.157, 0.026),
			Vector3(0.054, 0.065, 0.110), wing)
		folded.rotation.x = -0.23
	_hen_head = Node3D.new()
	rack.add_child(_hen_head)
	_hen_head.position = Vector3(0.0, 0.231, -0.116)
	_round(_hen_head, Vector3(0.0, 0.065, 0.003), Vector3(0.073, 0.091, 0.067), feathers)
	_round(_hen_head, Vector3(0.0, 0.149, 0.020), Vector3(0.029, 0.035, 0.045), comb)
	var bill := _round(_hen_head, Vector3(0.0, 0.072, -0.071), Vector3(0.030, 0.018, 0.048), beak)
	bill.rotation.x = -0.12
	for side: float in [-1.0, 1.0]:
		_round(_hen_head, Vector3(side * 0.061, 0.100, -0.033), Vector3(0.014, 0.012, 0.017), _rubber)
	_box(_hen_head, Vector3(0.091, 0.058, 0.078), Vector3(0.0, 0.166, -0.035), _rubber)
	_box(_hen_head, Vector3(0.049, 0.038, 0.008), Vector3(0.0, 0.166, -0.077), lens)


func _round(parent: Node3D, at: Vector3, radii: Vector3, tone: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = tone
	part.position = at
	part.scale = radii
	parent.add_child(part)
	return part


func _wheel(parent: Node3D, center: Vector3) -> Node3D:
	var wheel := Node3D.new()
	parent.add_child(wheel)
	wheel.position = center
	var ring := TorusMesh.new()
	ring.inner_radius = WHEEL_RADIUS - 0.035
	ring.outer_radius = WHEEL_RADIUS
	ring.rings = 24
	ring.ring_segments = 6
	var tire := MeshInstance3D.new()
	tire.mesh = ring
	tire.material_override = _rubber
	tire.rotation.z = PI * 0.5
	wheel.add_child(tire)
	var rim := MultiMesh.new()
	rim.transform_format = MultiMesh.TRANSFORM_3D
	var spoke := CylinderMesh.new()
	spoke.top_radius = 0.0035
	spoke.bottom_radius = 0.0035
	spoke.height = WHEEL_RADIUS - 0.026
	spoke.radial_segments = 4
	spoke.rings = 1
	rim.mesh = spoke
	rim.instance_count = 12
	for i in rim.instance_count:
		var radial := Basis(Vector3.RIGHT, TAU * i / rim.instance_count)
		rim.set_instance_transform(i, Transform3D(radial, radial.y * spoke.height * 0.5))
	var spokes := MultiMeshInstance3D.new()
	spokes.multimesh = rim
	spokes.material_override = _steel
	wheel.add_child(spokes)
	_tube(wheel, Vector3.LEFT * 0.060, Vector3.RIGHT * 0.060, 0.025, _steel)
	return wheel


func _tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, tone: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 8
	mesh.rings = 1
	var tube := MeshInstance3D.new()
	tube.mesh = mesh
	tube.material_override = tone
	var axis := (b - a).normalized()
	tube.quaternion = Quaternion(Vector3.UP, axis)
	tube.position = (a + b) * 0.5
	parent.add_child(tube)


func _box(parent: Node3D, size: Vector3, center: Vector3, tone: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = tone
	part.position = center
	parent.add_child(part)
	return part


func _paint(tone: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tone
	m.roughness = 0.83
	return m
