extends Node3D
## Original low-poly bird art, distinct from the original box placeholders.
## Fourteen flying birds at the original ring and vertical staggering.
var _birds:Array[Node3D]=[]
var _wings:Array[Node3D]=[]
var _phase:=0.0

func _ready()->void:
	var body:=SphereMesh.new();body.radius=.5;body.height=1.0;body.radial_segments=8;body.rings=4
	var wing:=PlaneMesh.new();wing.size=Vector2(.24,.15)
	var tail:=BoxMesh.new();tail.size=Vector3(.12,.035,.12)
	var gray:=StandardMaterial3D.new();gray.albedo_color=Color("#afb5b8");gray.roughness=.94
	var dark:=StandardMaterial3D.new();dark.albedo_color=Color("#687781");dark.roughness=.94;dark.cull_mode=BaseMaterial3D.CULL_DISABLED
	var neck:=StandardMaterial3D.new();neck.albedo_color=Color("#75868e")
	for i in 14:
		var ang:=float(i)*TAU/14.0
		var bird:=Node3D.new();bird.name="Pigeon_%02d"%i
		bird.position=Vector3(cos(ang)*5.5,float(i%3)*.6,sin(ang)*5.5)
		bird.rotation.y=-ang
		add_child(bird);_birds.append(bird)
		_piece(bird,body,gray,Vector3.ZERO,Vector3(.18,.15,.33))
		_piece(bird,body,neck,Vector3(0,.045,-.15),Vector3(.10,.12,.13))
		_piece(bird,tail,dark,Vector3(0,0,.20),Vector3.ONE)
		for side in [-1.0,1.0]:
			var hinge:=Node3D.new();hinge.position=Vector3(side*.075,0,-.03)
			bird.add_child(hinge);_wings.append(hinge)
			_piece(hinge,wing,dark,Vector3(side*.12,0,0),Vector3.ONE)

func _piece(parent:Node3D,shape:Mesh,mat:Material,at:Vector3,scale_value:Vector3)->void:
	var piece:=MeshInstance3D.new();piece.mesh=shape;piece.material_override=mat
	piece.position=at;piece.scale=scale_value;piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)

func advance(dt:float)->void:
	_phase+=dt
	rotation.y=fposmod(rotation.y+1.4*dt,TAU)
	for i in _wings.size():
		var side:float=-1.0 if i%2==0 else 1.0
		_wings[i].rotation.z=side*sin(_phase*18.0+float(i/2)*.8)*.9
