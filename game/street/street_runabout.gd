extends RefCounted

## Original narrow civilian runabout for East Street's outer frontage.
## This is one nondriveable prop with one body mesh. Unlike the survey car,
## its only interactive behavior is the static parked collision parcel.
const CENTER := Vector3(24.28, 0.0, 6.00)
const SIZE := Vector3(1.452, 1.334, 2.89)
const PAINT := Color("#b6a273")
const RUBBER := Color("#262b27")
const DEEP := Color("#343c39")
const GLASS := Color("#4e696b")
const METAL := Color("#9da195")
const HUB := 0.262
const TIRE := 0.262
const AXLES := [-0.863, 0.887]

var st := SurfaceTool.new()


func make_runabout() -> StaticBody3D:
	var stand := StaticBody3D.new()
	stand.name = "EastOuterRunabout"
	stand.position = CENTER
	stand.rotation.y = PI
	var shape := BoxShape3D.new()
	shape.size = SIZE
	var parcel := CollisionShape3D.new()
	parcel.name = "ParkedParcel"
	parcel.position.y = SIZE.y * 0.5
	parcel.shape = shape
	stand.add_child(parcel)
	stand.add_child(_body())
	return stand


func _body() -> MeshInstance3D:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lower_body()
	_cabin()
	_ends()
	for side: float in [-1.0, 1.0]:
		for axle: float in AXLES:
			_wheel(side, axle)
	st.index()
	var shell := MeshInstance3D.new()
	shell.name = "RunaboutBody"
	shell.mesh = st.commit()
	var finish := StandardMaterial3D.new()
	finish.roughness = 0.83
	finish.vertex_color_use_as_albedo = true
	shell.material_override = finish
	return shell


func _lower_body() -> void:
	# Very short hood/deck, rounded cheeks and a low sculpted sill.
	var sections := PackedVector3Array([Vector3(-1.42, 0.467, 0.550),
		Vector3(-1.28, 0.600, 0.618), Vector3(-0.74, 0.695, 0.665),
		Vector3(0.60, 0.709, 0.669), Vector3(1.22, 0.630, 0.618),
		Vector3(1.42, 0.485, 0.551)])
	var cuts := PackedFloat32Array()
	for p in sections:
		cuts.append(p.x)
	for ax: float in AXLES:
		for f: float in [-1.0, -0.76, -0.42, 0.0, 0.42, 0.76, 1.0]:
			cuts.append(ax+0.307*f)
	cuts.sort()
	for i in cuts.size()-1:
		var a := _profile(sections, cuts[i])
		var b := _profile(sections, cuts[i+1])
		for s: float in [-1.0, 1.0]:
			var out := Vector3.RIGHT*s
			var at := Vector3(s*(a.y-0.093), a.z, a.x)
			var bt := Vector3(s*(b.y-0.093), b.z, b.x)
			var waist_a := Vector3(s*a.y, a.z-0.158, a.x)
			var waist_b := Vector3(s*b.y, b.z-0.158, b.x)
			var lower_a := Vector3(s*(a.y-0.038), _arch(a.x), a.x)
			var lower_b := Vector3(s*(b.y-0.038), _arch(b.x), b.x)
			_quad(at, bt, Vector3(0.0, b.z+0.028, b.x), Vector3(0.0, a.z+0.028, a.x),
				PAINT.lightened(0.095), Vector3.UP)
			_quad(waist_a, waist_b, bt, at, PAINT, out+Vector3.UP*0.3)
			_quad(lower_a, lower_b, waist_b, waist_a, PAINT.darkened(0.10), out)
			_quad(lower_a, lower_b, lower_b-out*0.073-Vector3.UP*0.024, lower_a-out*0.073-Vector3.UP*0.024,
				RUBBER, Vector3.DOWN+out*0.3)
	for s: float in [-1.0, 1.0]:
		var p := sections[0] if s<0.0 else sections[-1]
		var a := Vector3(-p.y, 0.222, p.x)
		var b := Vector3(p.y, 0.222, p.x)
		var c := Vector3(p.y-0.093, p.z, p.x)
		var d := Vector3(-p.y+0.093, p.z, p.x)
		_quad(a, b, c, d, PAINT.darkened(0.043), Vector3.BACK*s)
		_triangle(d, c, Vector3(0.0, p.z+0.028, p.x), PAINT, Vector3.BACK*s)
	_quad(Vector3(-0.47, 0.193, -1.38), Vector3(0.47, 0.193, -1.38), Vector3(0.47, 0.193, 1.38),
		Vector3(-0.47, 0.193, 1.38), RUBBER, Vector3.DOWN)


func _profile(a: PackedVector3Array, z: float) -> Vector3:
	for i in a.size()-1:
		if z<=a[i+1].x:
			return a[i].lerp(a[i+1], inverse_lerp(a[i].x, a[i+1].x, z))
	return a[-1]


func _arch(z: float) -> float:
	for ax: float in AXLES:
		var d := absf(ax-z)
		if d < 0.308:
			# Flat sill meets the rim cut before the wheel hub plane.
			return maxf(0.22, HUB+sqrt(maxf(0.303*0.303-d*d, 0.0))-0.019)
	return 0.22


func _cabin() -> void:
	# A small rounded upper capsule and one distinctly tiny quarter window.
	var row := PackedVector3Array([Vector3(0.460, 1.105, -0.550), Vector3(0.506, 1.247, -0.255),
		Vector3(0.524, 1.260, 0.425), Vector3(0.467, 1.087, 0.890)])
	var crown := PackedFloat32Array([1.135, 1.306, 1.325, 1.125])
	var sill := PackedVector3Array([Vector3(0.567, 0.662, -0.844), Vector3(0.608, 0.665, 0.398),
		Vector3(0.568, 0.638, 1.05)])
	for i in row.size()-1:
		for side: float in [-1.0, 1.0]:
			var a := _side(row[i], side)
			var b := _side(row[i+1], side)
			var mid_a := Vector3(0.0, crown[i], a.z)
			var mid_b := Vector3(0.0, crown[i+1], b.z)
			var ridge_a := a.lerp(mid_a, 0.30)+Vector3.UP*0.012
			var ridge_b := b.lerp(mid_b, 0.30)+Vector3.UP*0.012
			_quad(a, b, ridge_b, ridge_a, PAINT.lightened(0.10), Vector3.UP+Vector3.RIGHT*side*0.45)
			_quad(ridge_a, ridge_b, mid_b, mid_a, PAINT.lightened(0.146), Vector3.UP)
	_window(_side(sill[0], -1.0), sill[0], row[0], _side(row[0], -1.0), Vector3.FORWARD)
	_window(_side(sill[-1], -1.0), sill[-1], row[-1], _side(row[-1], -1.0), Vector3.BACK)
	for n: int in [0, row.size()-1]:
		var flip: Vector3 = Vector3.FORWARD if n==0 else Vector3.BACK
		var mid := Vector3(0.0, crown[n], row[n].z)
		var cap := Vector3(0.0, row[n].y, row[n].z)
		for s: float in [-1.0, 1.0]:
			var out := _side(row[n], s)
			var ridge := out.lerp(mid, 0.30)+Vector3.UP*0.012
			_triangle(out, cap, ridge, PAINT, flip)
			_triangle(ridge, cap, mid, PAINT, flip)
	for s: float in [-1.0, 1.0]:
		var normal := Vector3.RIGHT*s
		var a := _side(sill[0], s)
		var b := _side(sill[1], s)
		var c := _side(sill[2], s)
		var top_a := _side(row[0], s)
		var round_point := _side(row[1], s)
		var top_b := _side(row[2], s)
		var top_c := _side(row[3], s)
		_window(a, b, top_b, top_a, normal)
		_triangle(top_a, top_b, round_point, PAINT.lightened(0.04), normal)
		var corner := c.lerp(b, 0.36)
		var top_corner := top_c.lerp(top_b, 0.38)
		_window(b, corner, top_corner, top_b, normal)
		_quad(corner, c, top_c, top_corner, PAINT, normal)


func _window(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	var l := a.lerp(b, 0.09).lerp(d, 0.105)
	var r := b.lerp(a, 0.09).lerp(c, 0.105)
	var h := c.lerp(d, 0.105).lerp(b, 0.09)
	var k := d.lerp(c, 0.105).lerp(a, 0.09)
	_quad(a, b, r, l, DEEP, n)
	_quad(a, l, k, d, PAINT, n)
	_quad(r, b, c, h, PAINT, n)
	_quad(k, h, c, d, PAINT.lightened(0.035), n)
	_triangle(l, r, h, GLASS, n)
	_triangle(l, h, k, GLASS.lightened(0.10), n)


func _ends() -> void:
	for s: float in [-1.0, 1.0]:
		var z := 1.430*s
		var n := Vector3.BACK*s
		_quad(Vector3(-0.455, 0.253, z), Vector3(0.455, 0.253, z), Vector3(0.468, 0.310, z),
				Vector3(-0.468, 0.310, z), RUBBER, n)
		for p: float in [-1.0, 1.0]:
			var center := Vector3(p*0.285, 0.414, z+s*0.007)
			var color := Color("#e7dfc2") if s<0.0 else Color("#b14c3c")
			_disk(center, Vector3.RIGHT, Vector3.UP, n, Vector2(0.100, 0.073 if s<0.0 else 0.048), 8, color)
		_quad(Vector3(-0.115, 0.353, z+s*0.007), Vector3(0.115, 0.353, z+s*0.007),
				Vector3(0.115, 0.387, z+s*0.007), Vector3(-0.115, 0.387, z+s*0.007), METAL, n)


func _wheel(side: float, ax: float) -> void:
	var outer := Vector3(side*0.725, HUB, ax)
	var inset := outer-Vector3.RIGHT*side*0.038
	var inward := outer-Vector3.RIGHT*side*0.152
	var out := Vector3.RIGHT*side
	for i in 12:
		var a := float(i)*TAU/12.0
		var b := float(i+1)*TAU/12.0
		var da := Vector3(0.0, cos(a), sin(a))
		var db := Vector3(0.0, cos(b), sin(b))
		_quad(inset+da*TIRE, inward+da*TIRE, inward+db*TIRE, inset+db*TIRE, RUBBER, da+db)
		_quad(outer+da*0.189, inset+da*TIRE, inset+db*TIRE, outer+db*0.189, DEEP, out)
	_disk(outer, Vector3.UP, Vector3.BACK, out, Vector2(0.189, 0.189), 12, METAL)
	_disk(outer+out*0.0001, Vector3.UP, Vector3.BACK, out, Vector2(0.085, 0.085), 10, DEEP)


func _disk(c: Vector3, u: Vector3, v: Vector3, n: Vector3, r: Vector2, sides: int, col: Color) -> void:
	for i in sides:
		var a := float(i)*TAU/float(sides)
		var b := float(i+1)*TAU/float(sides)
		_triangle(c, c+u*cos(a)*r.x+v*sin(a)*r.y, c+u*cos(b)*r.x+v*sin(b)*r.y, col, n)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, co: Color, dir: Vector3) -> void:
	_triangle(a, b, c, co, dir)
	_triangle(a, c, d, co, dir)


func _triangle(a: Vector3, b: Vector3, c: Vector3, co: Color, dir: Vector3) -> void:
	var n := (c-a).cross(b-a)
	if n.length_squared()<=0.0000000001:
		return
	n = n.normalized()
	var order := [a, b, c]
	if n.dot(dir)<0.0:
		n = -n
		order = [a, c, b]
	for p: Vector3 in order:
		st.set_normal(n)
		st.set_color(co)
		st.add_vertex(p)


func _side(p: Vector3, s: float) -> Vector3:
	return Vector3(p.x*s, p.y, p.z)
