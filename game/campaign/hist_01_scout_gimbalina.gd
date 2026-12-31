extends RefCounted
## One display mesh for the early-cart companion. No sensor, collision or state.
const PERCH := Vector3(-0.28, 0.40, 0.02)
const BEARING_DEG := 42.0
const FEATHER := Color("#cba779")
const WING := Color("#927052")
const TAIL := Color("#674d3b")
const COMB := Color("#c74335")
const OCHRE := Color("#eab557")
const EYE := Color("#302a26")


static func perched(display_layer: int) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var oval := SphereMesh.new()
	oval.radial_segments = 8
	oval.rings = 2
	var sphere := oval.get_mesh_arrays()
	_piece(st, sphere, Vector3(0, 0.165, 0.028), Vector3(0.182, 0.18, 0.236), FEATHER)
	_piece(st, sphere, Vector3(0, 0.238, -0.051), Vector3(0.107, 0.155, 0.126), FEATHER)
	_piece(st, sphere, Vector3(0, 0.289, -0.094), Vector3(0.111, 0.112, 0.106), FEATHER)
	for side: float in [-1.0, 1.0]:
		_piece(st, sphere, Vector3(side * 0.069, 0.166, 0.055), Vector3(0.06, 0.11, 0.155), WING)
		_piece(st, sphere, Vector3(side * 0.032, 0.027, 0.016), Vector3(0.016, 0.054, 0.018), OCHRE)
		_piece(st, sphere, Vector3(side * 0.032, 0.009, -0.003), Vector3(0.029, 0.018, 0.069), OCHRE)
		_piece(st, sphere, Vector3(side * 0.048, 0.302, -0.119), Vector3(0.015, 0.023, 0.021), EYE)
	_piece(st, sphere, Vector3(0, 0.235, 0.128), Vector3(0.095, 0.145, 0.062), TAIL, Basis(Vector3.RIGHT, 0.58))
	_piece(st, sphere, Vector3(0, 0.349, -0.094), Vector3(0.034, 0.062, 0.065), COMB)
	_piece(st, sphere, Vector3(0, 0.351, -0.070), Vector3(0.033, 0.048, 0.043), COMB)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.026
	cone.height = 0.071
	cone.radial_segments = 5
	cone.rings = 0
	_piece(st, cone.get_mesh_arrays(), Vector3(0, 0.282, -0.155), Vector3.ONE, OCHRE, Basis(Vector3.RIGHT, -PI / 2.0))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	st.set_material(material)
	st.index()
	var node := MeshInstance3D.new()
	node.name = "GimbalinaPerch"
	node.mesh = st.commit()
	node.layers = display_layer
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = PERCH
	node.rotation_degrees.y = BEARING_DEG
	return node


static func _piece(st: SurfaceTool, arrays: Array, at: Vector3, extent: Vector3,
		color: Color, orientation := Basis.IDENTITY) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for index in indices:
		st.set_color(color)
		st.set_normal((orientation * (normals[index] / extent)).normalized())
		st.add_vertex(at + orientation * (vertices[index] * extent))
