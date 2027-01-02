extends MeshInstance3D
## Original-art low-poly canine; one vertex-colored mesh, no attack
## collision or simulated survey contribution other than visible geometry.

func _ready()->void:
	name="StreetDogBody"
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sphere:=SphereMesh.new();sphere.radial_segments=10;sphere.rings=4
	var arrays:=sphere.get_mesh_arrays()
	var tan:=Color("#966039");var dark:=Color("#583c29");var cream:=Color("#c49360")
	# Long oval body, raised neck/head, short muzzle and rounded paws.
	_piece(st,arrays,Vector3(0,.36,.02),Vector3(.31,.32,.65),tan)
	_piece(st,arrays,Vector3(0,.47,-.27),Vector3(.24,.31,.26),tan)
	_piece(st,arrays,Vector3(0,.52,-.39),Vector3(.25,.26,.25),cream)
	_piece(st,arrays,Vector3(0,.47,-.54),Vector3(.16,.12,.22),dark)
	_piece(st,arrays,Vector3(0,.49,-.631),Vector3(.13,.09,.06),Color("#302820"))
	for side in [-1.0,1.0]:
		_piece(st,arrays,Vector3(side*.105,.57,-.34),Vector3(.085,.17,.12),dark,Basis(Vector3.FORWARD,side*.25))
		_piece(st,arrays,Vector3(side*.094,.548,-.478),Vector3(.027,.027,.027),Color("#29251e"))
		for z in [-.20,.24]:
			_piece(st,arrays,Vector3(side*.104,.18,z),Vector3(.095,.32,.11),tan)
			_piece(st,arrays,Vector3(side*.104,.046,z-.021),Vector3(.13,.092,.17),dark)
	_piece(st,arrays,Vector3(0,.47,.38),Vector3(.085,.095,.30),tan,Basis(Vector3.RIGHT,-.50))
	var material:=StandardMaterial3D.new();material.vertex_color_use_as_albedo=true;material.roughness=.92
	st.set_material(material);st.index();mesh=st.commit()
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _piece(st:SurfaceTool,arrays:Array,at:Vector3,size:Vector3,color:Color,orientation:=Basis.IDENTITY)->void:
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	for i in indices:
		st.set_color(color)
		st.set_normal((orientation*(normals[i]/size)).normalized())
		st.add_vertex(at+orientation*(vertices[i]*size))
