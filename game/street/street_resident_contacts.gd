extends MultiMeshInstance3D
## Depot residents walk on authored flat pavements. Use their animated shoe
## positions rather than a blob following the character's pelvis.

const Shade = preload("res://street/street_resident_contact.gdshader")
const Human = preload("res://street/street_human.gd")
const FOOTPRINT := Vector3(0.34, 1.0, 0.52)
const HIDDEN := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.DOWN)
const TOE := Vector3(0, -Human.SOLE_HEIGHT, -0.183)
const HEEL := Vector3(0, -Human.SOLE_HEIGHT, 0.069)
var _residents: Array[Node3D] = []
var _poses: Array[Transform3D] = []
var _weights: PackedFloat32Array = []


func configure(residents: Array[Node3D]) -> void:
	_residents = residents
	_poses.resize(residents.size() * 2)
	_weights.resize(_poses.size())
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_custom_data = true
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	mesh.mesh = quad
	mesh.instance_count = _poses.size()
	mesh.custom_aabb = AABB(Vector3(-37, 0.06, -37), Vector3(74, 0.04, 74))
	multimesh = mesh
	var finish := ShaderMaterial.new()
	finish.shader = Shade
	material_override = finish
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	refresh_contacts(true)


func _process(_delta: float) -> void:
	refresh_contacts(false)


func refresh_contacts(force: bool) -> void:
	for i in _residents.size():
		var resident: Variant = _residents[i]
		var shown: bool = is_instance_valid(resident) and resident.is_visible_in_tree()
		var pavement: float = resident.position.y if shown else 0.0
		var avatar: Human = resident._avatar if shown else null
		for side in 2:
			var slot := i * 2 + side
			var sample := HIDDEN
			var weight := 0.0
			if shown:
				var ankle: Node3D = avatar._ankles[side]
				var toe := ankle.to_global(TOE)
				var heel := ankle.to_global(HEEL)
				var foot := heel.lerp(toe, 0.55)
				var axis := Vector3(heel.x - toe.x, 0.0, heel.z - toe.z).normalized()
				weight = 1.0 - smoothstep(0.005, 0.105, minf(toe.y, heel.y) - pavement)
				var size := FOOTPRINT * lerpf(1.15, 1.0, weight)
				var basis := Basis(Vector3.UP, atan2(axis.x, axis.z)) * Basis.from_scale(size)
				sample = Transform3D(basis, Vector3(foot.x, pavement + 0.009, foot.z))
			if force or not sample.is_equal_approx(_poses[slot]):
				multimesh.set_instance_transform(slot, sample)
				_poses[slot] = sample
			if force or absf(weight - _weights[slot]) > 0.005:
				multimesh.set_instance_custom_data(slot, Color(weight, 0.0, 0.0, 0.0))
				_weights[slot] = weight
