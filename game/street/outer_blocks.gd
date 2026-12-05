extends Node3D
## Secondary blocks close the long sightlines beyond the four intersections.

# Each entry holds a ground centre and an original building envelope.
const BLOCKS := [
	[Vector3(-36, 0, -50), Vector3(17, 10, 10)],
	[Vector3(-20, 0, -57), Vector3(11, 17, 14)],
	[Vector3(-5, 0, -58), Vector3(12, 22, 13)],
	[Vector3(10, 0, -58), Vector3(14, 13, 12)],
	[Vector3(23, 0, -55), Vector3(12, 18, 14)],
	[Vector3(38, 0, -51), Vector3(13, 10, 13)],
	[Vector3(52, 0, -27), Vector3(14, 11, 14)],
	[Vector3(55, 0, -11), Vector3(13, 16, 14)],
	[Vector3(56, 0, 8), Vector3(12, 20, 17)],
	[Vector3(51, 0, 27), Vector3(12, 12, 15)],
	[Vector3(35, 0, 52), Vector3(16, 10, 12)],
	[Vector3(17, 0, 57), Vector3(14, 16, 13)],
	[Vector3(0, 0, 59), Vector3(13, 12, 12)],
	[Vector3(-14, 0, 57), Vector3(11, 18, 12)],
	[Vector3(-34, 0, 51), Vector3(15, 12, 12)],
	[Vector3(-52, 0, 30), Vector3(13, 14, 17)],
	[Vector3(-56, 0, 12), Vector3(13, 11, 14)],
	[Vector3(-53, 0, -6), Vector3(13, 18, 15)],
	[Vector3(-51, 0, -26), Vector3(12, 12, 16)],
]
const WALL_COLORS := [Color("#757771"), Color("#727e79"), Color("#827669")]


func _ready() -> void:
	var materials: Array[StandardMaterial3D] = []
	for tint: Color in WALL_COLORS:
		var wall := StandardMaterial3D.new()
		wall.albedo_color = tint
		wall.roughness = 0.94
		materials.append(wall)
	var roof := StandardMaterial3D.new()
	roof.albedo_color = Color("#606761")
	for index in BLOCKS.size():
		var ground: Vector3 = BLOCKS[index][0]
		var size: Vector3 = BLOCKS[index][1]
		_add_box(ground + Vector3.UP * size.y * 0.5, size,
			materials[index % materials.size()], true)
		_add_box(ground + Vector3.UP * size.y, Vector3(size.x + 0.2, 0.4, size.z + 0.2),
			roof, false)
		if index % 3 == 0:
			_add_box(ground + Vector3(-size.x * 0.15, size.y + 0.9, 0),
				Vector3(size.x * 0.38, 1.8, size.z * 0.31), roof, false)


func _add_box(center: Vector3, size: Vector3, material: Material, solid: bool) -> void:
	var box := BoxMesh.new()
	box.size = size
	var model := MeshInstance3D.new()
	model.mesh = box
	model.material_override = material
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.position = center
	add_child(model)
	if solid:
		var body := StaticBody3D.new()
		body.position = center
		add_child(body)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
