extends "res://street/street_vehicle_procedural.gd"
## Small original delivery van. The steel cargo body keeps it recognisable
## even with the front glass turned away from the camera.

const ParkedFactory = preload("res://street/street_parked_factory.gd")

const FOOTPRINT := ParkedFactory.VAN_FOOTPRINT
const CURB_MARK := ParkedFactory.CURB_MARK
const COACH_PAINT := Color("#929c83")
const WING := Color("#647467")

static var _van_samples: Array = []


# The parked commercial van gets the same rounded wheel profile as traffic.
func _delivery_round_wheels() -> bool:
	return true


func _cab_pulls_enabled() -> bool:
	return true


func make_van() -> StaticBody3D:
	if _van_samples.is_empty():
		_paint = COACH_PAINT
		_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_body(false, false)
		_cargo_shell()
		_van_ends()
		for side: float in [-1.0, 1.0]:
			_utility_mirror(side)
			for axle in AXLES:
				_wheel(side, axle, false, true)
		_rear_door_hinges()
		if _cab_pulls_enabled():
			for side: float in [-1.0, 1.0]:
				_cab_pull(side)
		_surface.index()
		_van_samples = _surface.commit_to_arrays()
	return ParkedFactory.build_van(_van_samples)


# The pressed front cabin door now has a recognizable, rounded pull,
# distinct from the rear cargo slider. Both stay inside the existing
# mirror/wheel envelope and share the original single opaque surface.
func _cab_pull(side: float) -> void:
	var out := Vector3.RIGHT * side
	var backing := PackedVector2Array([Vector2(-0.369,0.170),Vector2(-0.181,0.170),
		Vector2(-0.165,0.183),Vector2(-0.165,0.226),Vector2(-0.181,0.239),
		Vector2(-0.369,0.239),Vector2(-0.385,0.226),Vector2(-0.385,0.183)])
	for i in range(1, backing.size()-1):
		_triangle(Vector3(side*0.882,backing[0].y,backing[0].x),
			Vector3(side*0.882,backing[i].y,backing[i].x),
			Vector3(side*0.882,backing[i+1].y,backing[i+1].x),Color("#39433c"),out)
	var outer: Array[Vector3] = [Vector3(side*0.884,0.186,-0.363),Vector3(side*0.884,0.186,-0.187),
		Vector3(side*0.884,0.224,-0.187),Vector3(side*0.884,0.224,-0.363)]
	var grip: Array[Vector3] = [Vector3(side*0.900,0.191,-0.351),Vector3(side*0.900,0.191,-0.199),
		Vector3(side*0.900,0.220,-0.199),Vector3(side*0.900,0.220,-0.351)]
	var lower := Color("#555e53")
	var upper := Color("#a7ad9a")
	_tinted_quad(grip,PackedColorArray([lower,lower,upper,upper]),out)
	for i in 4:
		var j := (i+1)%4
		var bevel := (outer[j]-outer[i]).cross(grip[i]-outer[i])
		if bevel.dot(out)<0.0:bevel=-bevel
		_quad(outer[i],outer[j],grip[j],grip[i],Color("#666e60") if i==2 else Color("#474f47"),bevel)


func _utility_mirror(side: float) -> void:
	# The work van uses tall rectangular mirrors, not the lower wagon
	# pods. Keep the same opaque batch and narrower than the wheel envelope.
	var out := Vector3.RIGHT * side
	var near := 0.806 * side
	var far := 0.930 * side
	var housing := Color("#3f4540")
	var face := Color("#747e75")
	var fo := PackedVector3Array([Vector3(near, 0.336, -0.976), Vector3(far, 0.350, -0.965),
		Vector3(far, 0.488, -0.957), Vector3(near, 0.502, -0.969)])
	var aft := PackedVector3Array([Vector3(near, 0.327, -0.894), Vector3(far, 0.341, -0.881),
		Vector3(far, 0.495, -0.884), Vector3(near, 0.507, -0.899)])
	_tinted_quad([fo[0], fo[1], fo[2], fo[3]], _utility_mirror_front_tints(housing), Vector3.FORWARD)
	_quad(aft[0], aft[1], aft[2], aft[3], face, Vector3.BACK)
	_quad(fo[1], aft[1], aft[2], fo[2], housing, out)
	_quad(fo[3], fo[2], aft[2], aft[3], housing.lightened(0.10), Vector3.UP)
	_quad(aft[0], aft[1], fo[1], fo[0], TRIM, Vector3.DOWN)
	_quad(fo[0], fo[3], aft[3], aft[0], housing.darkened(0.14), -out)
	var stem := 0.744 * side
	_quad(Vector3(stem, 0.304, -0.892), Vector3(near, 0.358, -0.944),
		Vector3(near, 0.358, -0.904), Vector3(stem, 0.304, -0.852), TRIM, Vector3.UP)
	_quad(Vector3(stem, 0.297, -0.891), Vector3(near, 0.349, -0.938),
		Vector3(near, 0.349, -0.909), Vector3(stem, 0.297, -0.852), TRIM, Vector3.DOWN)


# Restrained diffuse plastic shading on the existing mirror housing:
# darker rolled base, softly worn crown; no extra geometry or draw.
func _utility_mirror_front_tints(housing: Color) -> PackedColorArray:
	return PackedColorArray([housing.darkened(0.20), housing.darkened(0.22),
		housing.lightened(0.13), housing.lightened(0.16)])


func _cargo_shell() -> void:
	var bases: PackedVector3Array = [
		Vector3(0.75, 0.272, -1.12), Vector3(0.771, 0.272, -0.12),
		Vector3(0.782, 0.268, 1.47), Vector3(0.739, 0.253, 1.88),
	]
	var shoulders: PackedVector3Array = [
		Vector3(0.655, 0.984, -0.73), Vector3(0.736, 1.025, -0.12),
		Vector3(0.739, 1.023, 1.47), Vector3(0.678, 0.952, 1.83),
	]
	var skin: PackedVector3Array = [
		Vector3(0.582, 1.048, -0.69), Vector3(0.657, 1.079, -0.11),
		Vector3(0.656, 1.077, 1.40), Vector3(0.611, 1.032, 1.81),
	]
	_window(_side_point(bases[0], -1), _side_point(bases[0], 1),
		_side_point(shoulders[0], 1), _side_point(shoulders[0], -1),
		Vector3.FORWARD, 0.08, Glass.Pane.FRONT)
	_parked_wipers(bases[0], shoulders[0])
	for index in range(bases.size() - 1):
		var a := bases[index]
		var b := bases[index + 1]
		var c := shoulders[index + 1]
		var d := shoulders[index]
		var p := skin[index]
		var q := skin[index + 1]
		if index == 1:
			_cargo_roof_press(p, q)
		else:
			_quad(_side_point(p, -1), _side_point(q, -1), _side_point(q, 1), _side_point(p, 1),
				COACH_PAINT.lightened(0.135), Vector3.UP)
		for side: float in [-1, 1]:
			var out := Vector3.RIGHT * side
			if index == 0:
				var split := Vector3(a.x, a.y, a.z + 0.18)
				_window(_side_point(split, side), _side_point(b, side), _side_point(c, side),
					_side_point(d, side), out, 0.091, Glass.Pane.SIDE_FRONT, side < 0)
				_quad(_side_point(a, side), _side_point(split, side), _side_point(d, side),
					_side_point(a.lerp(d, 0.38), side), WING, out)
			elif index == 1:
				_cargo_press(a, b, c, d, side)
				if side > 0.0:
					_cargo_slider(a, b, c, d, side)
				else:
					_side_depot_mark(a, b, c, d, side)
			else:
				_quad(_side_point(a, side), _side_point(b, side), _side_point(c, side), _side_point(d, side),
					COACH_PAINT, out)
			# Darken the eave from below without changing the original bevel.
			# The bright roof edge remains at the existing body seam.
			var gutter := Color("#555f51")
			var lip := COACH_PAINT.lightened(0.07)
			_tinted_quad([_side_point(d, side), _side_point(c, side), _side_point(q, side), _side_point(p, side)],
				PackedColorArray([gutter, gutter, lip, lip]), out + Vector3.UP)
	_quad(_side_point(shoulders[0], -1), _side_point(shoulders[0], 1),
		_side_point(skin[0], 1), _side_point(skin[0], -1), COACH_PAINT.lightened(0.09), Vector3.FORWARD)
	# Sample the existing soft folded-door groove below its stamped
	# handle. The painted surround sits beneath the existing center seam
	# and raised latch. No new atlas, material or vertices.
	var rear_corners: Array[Vector3] = [_side_point(bases[3], -1),
		_side_point(bases[3], 1), _side_point(shoulders[3], 1), _side_point(shoulders[3], -1)]
	var surround_uv := PackedVector2Array([Vector2(73.5, 91.0), Vector2(122.5, 91.0),
		Vector2(122.5, 76.4), Vector2(73.5, 76.4)])
	for i in surround_uv.size():
		surround_uv[i] /= 128.0
	_tinted_quad(rear_corners, PackedColorArray([COACH_PAINT, COACH_PAINT, COACH_PAINT, COACH_PAINT]),
		Vector3.BACK, surround_uv)
	_quad(_side_point(shoulders[3], -1), _side_point(shoulders[3], 1),
		_side_point(skin[3], 1), _side_point(skin[3], -1), COACH_PAINT.lightened(0.06), Vector3.BACK)
	# Twin rear delivery doors, not a broad wagon liftgate.
	_rear_door_strip(-0.014, 0.014, 0.283, 0.879, WING.darkened(0.26))
	_rear_door_strip(0.065, 0.234, 0.541, 0.586, TRIM)
	_depot_number()
	_flat_panel(-0.09, 0.09, -0.051, 0.048, 1.937, Color("#c9c2a4"), Vector3.BACK)


# Two shallow longitudinal stiffening grooves in the existing cargo roof.
# The end and side vertices remain on the old cap, with the press inward.
func _cargo_roof_press(p: Vector3, q: Vector3) -> void:
	var lanes := PackedFloat32Array([-1.0, -0.65, -0.52, -0.40, -0.27, 0.27, 0.40, 0.52, 0.65, 1.0])
	var recess := PackedFloat32Array([0.0, 0.0, 0.005, 0.005, 0.0, 0.0, 0.005, 0.005, 0.0, 0.0])
	var shade := PackedFloat32Array([0.0, 0.0, 0.08, 0.08, 0.0, 0.0, 0.08, 0.08, 0.0, 0.0])
	var bands := PackedFloat32Array([0.0, 0.10, 0.90, 1.0])
	var base := COACH_PAINT.lightened(0.135)
	for row in range(bands.size() - 1):
		for lane in range(lanes.size() - 1):
			var points: Array[Vector3] = []
			var tones := PackedColorArray()
			for corner: Vector2i in [Vector2i(row,lane), Vector2i(row+1,lane), Vector2i(row+1,lane+1), Vector2i(row,lane+1)]:
				var t := bands[corner.x]
				var profile := p.lerp(q, t)
				var amount := 0.0 if corner.x == 0 or corner.x == bands.size()-1 else 1.0
				points.append(Vector3(profile.x * lanes[corner.y], profile.y - recess[corner.y]*amount, profile.z))
				tones.append(base.darkened(shade[corner.y]*amount))
			_tinted_quad(points, tones, Vector3.UP)


func _parked_wipers(sill: Vector3, top: Vector3) -> void:
	# Subdued parked arms ride above the lower gasket of the original
	# raked windscreen. They share the van's opaque shell and paint atlas.
	for x: float in [-0.52, 0.04]:
		var heel := Vector2(x, sill.y + 0.072)
		var joint := heel + Vector2(0.187, 0.076)
		_wiper_strip(heel, joint, 0.027, 0.006, Color("#586859"), sill, top)
		_wiper_strip(joint - Vector2(0.149, 0.018), joint + Vector2(0.262, 0.016),
			0.031, 0.010, Color("#60685b"), sill, top)
		_wiper_strip(heel - Vector2(0.022, 0), heel + Vector2(0.022, 0),
			0.040, 0.010, Color("#4e5d4f"), sill, top)


func _wiper_strip(a: Vector2, b: Vector2, width: float, proud: float,
		tone: Color, sill: Vector3, top: Vector3) -> void:
	var edge := (b - a).orthogonal().normalized() * width * 0.5
	var points := PackedVector3Array()
	for p: Vector2 in [a - edge, b - edge, b + edge, a + edge]:
		var z := lerpf(sill.z, top.z, inverse_lerp(sill.y, top.y, p.y))
		points.append(Vector3(p.x, p.y, z - proud))
	var outward := Vector3(0, top.z - sill.z, sill.y - top.y).normalized()
	_quad(points[0], points[1], points[2], points[3], tone, outward)


func _cargo_press(a: Vector3, b: Vector3, c: Vector3, d: Vector3, side: float) -> void:
	# Replace the floating stripe with a baked shallow stamping across the
	# actual steel face. Split the stock diagonal, leaving both planes fixed.
	var points := [a, b, c, d, a.lerp(c, 0.5)]
	var local := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0),
		Vector2(0, 0), Vector2(0.5, 0.5)]
	var out := Vector3.RIGHT * side
	for i in 4:
		var next := (i + 1) % 4
		_triangle(_side_point(points[i], side), _side_point(points[next], side),
			_side_point(points[4], side), COACH_PAINT, out,
			Glass.parked_cargo_texcoord(local[i]), Glass.parked_cargo_texcoord(local[next]),
			Glass.parked_cargo_texcoord(local[4]), _cargo_face_mid_tint())


func _cargo_face_mid_tint() -> Color:
	# A broad satin highlight on the stamped center, fading to the
	# original paint at every seam. No additional texture, draw or vertex.
	return Color("#a6ae9a")


# Mark the kerb-side sliding cargo door on the pressed steel, not as
# another box standing in front of it. The same four stock panel vertices
# define both original planes, so the gap follows the tapered shoulder.
func _cargo_slider(a: Vector3, b: Vector3, c: Vector3, d: Vector3, side: float) -> void:
	var gap := Color("#657268")
	var return_edge := Color("#84907f")
	_slider_stamp(Rect2(0.100, 0.132, 0.760, 0.026), a, b, c, d, side, gap)
	_slider_stamp(Rect2(0.100, 0.857, 0.760, 0.025), a, b, c, d, side, return_edge)
	_slider_stamp(Rect2(0.100, 0.158, 0.014, 0.699), a, b, c, d, side, gap)
	_slider_stamp(Rect2(0.846, 0.158, 0.014, 0.699), a, b, c, d, side, return_edge)
	_slider_stamp(Rect2(0.165, 0.558, 0.112, 0.064), a, b, c, d, side, Color("#414e45"))
	_slider_stamp(Rect2(0.183, 0.598, 0.076, 0.015), a, b, c, d, side, Color("#8c9788"), 0.004)


# Match the original DEPOT 07 cargo-door mark on the body side a
# pedestrian sees from the road. This is opaque paint on the stock steel.
func _side_depot_mark(a: Vector3, b: Vector3, c: Vector3, d: Vector3, side: float) -> void:
	var ink := Color("#bec3aa")
	var dim := Color("#aeb9a0")
	for stroke: Rect2 in [
			Rect2(0.320, 0.230, 0.190, 0.062),
			Rect2(0.320, 0.570, 0.190, 0.062),
			Rect2(0.320, 0.292, 0.037, 0.278),
			Rect2(0.473, 0.292, 0.037, 0.278),
			Rect2(0.558, 0.230, 0.202, 0.062)]:
		_slider_stamp(stroke, a, b, c, d, side, ink)
	# A continuous diagonal, clipped like the existing cargo door outlines.
	var strokes: Array[Vector2] = [Vector2(0.721, 0.292), Vector2(0.760, 0.292),
		Vector2(0.635, 0.632), Vector2(0.596, 0.632)]
	_stamp_polygon(strokes, a, b, c, d, side, dim, 0.003)


func _slider_stamp(box: Rect2, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		side: float, color: Color, proud := 0.003) -> void:
	_stamp_polygon([box.position, Vector2(box.end.x, box.position.y), box.end,
		Vector2(box.position.x, box.end.y)], a, b, c, d, side, color, proud)


func _stamp_polygon(corners: Array[Vector2], a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		side: float, color: Color, proud: float) -> void:
	# Clip each mark at the steel panel's original diagonal.
	for lower in [true, false]:
		var polygon: Array[Vector3] = []
		for i in corners.size():
			var point: Vector2 = corners[i]
			var after: Vector2 = corners[(i + 1) % corners.size()]
			var sign_a := (point.x - point.y) * (1.0 if lower else -1.0)
			var sign_b := (after.x - after.y) * (1.0 if lower else -1.0)
			if sign_a >= 0.0:
				polygon.append(_slider_point(point, a, b, c, d, side, lower, proud))
			if sign_a * sign_b < 0.0:
				var cross := point.lerp(after, sign_a / (sign_a - sign_b))
				polygon.append(_slider_point(cross, a, b, c, d, side, lower, proud))
		for i in range(1, polygon.size() - 1):
			_triangle(polygon[0], polygon[i], polygon[i + 1], color, Vector3.RIGHT * side)


func _slider_point(uv: Vector2, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		side: float, lower: bool, proud: float) -> Vector3:
	var on_face := a + (b - a) * uv.x + (c - b) * uv.y if lower else \
		a + (c - d) * uv.x + (d - a) * uv.y
	var at := _side_point(on_face, side)
	at.x += side * proud
	return at


func _depot_number() -> void:
	# Match the nearby Depot 07 sign with aged paint. No floating plate or texture.
	var ink := Color("#d2cbb3")
	_rear_door_strip(-0.515, -0.375, 0.758, 0.788, ink)
	_rear_door_strip(-0.515, -0.375, 0.591, 0.621, ink)
	_rear_door_strip(-0.515, -0.487, 0.621, 0.758, ink)
	_rear_door_strip(-0.403, -0.375, 0.621, 0.758, ink)
	_rear_door_strip(-0.328, -0.182, 0.758, 0.788, ink)
	_quad(_door_at(-0.214, 0.758), _door_at(-0.182, 0.758),
		_door_at(-0.261, 0.591), _door_at(-0.293, 0.591), ink, Vector3.BACK)


func _door_at(x: float, y: float) -> Vector3:
	return Vector3(x, y, lerpf(1.88, 1.83, inverse_lerp(0.253, 0.952, y)) + 0.004)


func _rear_door_strip(left: float, right: float, bottom: float, top: float, tone: Color) -> void:
	_quad(_door_at(left, bottom), _door_at(right, bottom),
		_door_at(right, top), _door_at(left, top), tone, Vector3.BACK)


# Narrow paint-worn steel hinge straps on the twin rear cargo doors.
# Keep the tiny shapes on the existing door rake and behind the bumper.
func _rear_door_hinges() -> void:
	const WIDTH_START := 0.535
	const WIDTH_END := 0.633
	const HEIGHT := 0.048
	for side: float in [-1.0, 1.0]:
		var x0 := minf(side * WIDTH_START, side * WIDTH_END)
		var x1 := maxf(side * WIDTH_START, side * WIDTH_END)
		for y: float in [0.362, 0.722]:
			_tinted_quad([_door_at(x0, y), _door_at(x1, y),
				_door_at(x1, y + HEIGHT), _door_at(x0, y + HEIGHT)],
				PackedColorArray([Color("#52584e"), Color("#555b50"),
					Color("#99a087"), Color("#9ea38a")]), Vector3.BACK)


func _side_point(point: Vector3, side: float) -> Vector3:
	return Vector3(point.x * side, point.y, point.z)


func _van_ends() -> void:
	_flat_panel(-0.71, 0.71, -0.188, -0.064, -1.953, TRIM, Vector3.FORWARD)
	# Give the loading bumper a lighter rolled edge and a dark lower
	# face. Keep both original triangles, silhouette and static collision.
	_tinted_quad([Vector3(-0.735, -0.195, 1.953), Vector3(0.735, -0.195, 1.953),
		Vector3(0.735, -0.076, 1.953), Vector3(-0.735, -0.076, 1.953)],
		PackedColorArray([Color("#272a27"), Color("#272a27"), Color("#656d64"), Color("#656d64")]),
		Vector3.BACK)
	_flat_panel(-0.425, 0.425, -0.018, 0.113, -1.933, TRIM, Vector3.FORWARD)
	for rail: float in [0.018, 0.053, 0.087]:
		_flat_panel(-0.36, 0.36, rail, rail + 0.013, -1.936, Color("#6a7567"), Vector3.FORWARD)
	for side: float in [-1, 1]:
		# The sealed glass sits inside a black rubber edge, not directly
		# on the body paint. Remain inside the stock bumper depth.
		_flat_panel(side * 0.435, side * 0.720, -0.041, 0.137, -1.934,
			Color("#353d36"), Vector3.FORWARD)
		# A lighter upper glass edge and a shaded lower reflector make the
		# sealed beam read as unlit glass. No new faces or material.
		var x0 := side * 0.464
		var x1 := side * 0.690
		var low := Color("#a9a89a")
		var high := Color("#eee5c4")
		_tinted_quad([Vector3(x0, -0.011, -1.936), Vector3(x1, -0.011, -1.936),
			Vector3(x1, 0.105, -1.936), Vector3(x0, 0.105, -1.936)],
			PackedColorArray([low, low, high, high]), Vector3.FORWARD)
		# Period upright lenses sit against the sealed cargo doors.
		# Keep the original opaque batch and both flat lens faces.
		_rear_lens_tone(side)


func _rear_lens_tone(side: float) -> void:
	# The original unlit lenses are molded plastic: dark lower glass,
	# softly lit upper reflector edges. Keep the existing shapes and UVs.
	_tinted_quad([_door_at(side * 0.605, 0.272), _door_at(side * 0.704, 0.272),
		_door_at(side * 0.704, 0.465), _door_at(side * 0.605, 0.465)],
		PackedColorArray([Color("#773c31"), Color("#773c31"), Color("#c05c4a"), Color("#c05c4a")]), Vector3.BACK)
	_tinted_quad([_door_at(side * 0.605, 0.472), _door_at(side * 0.704, 0.472),
		_door_at(side * 0.704, 0.523), _door_at(side * 0.605, 0.523)],
		PackedColorArray([Color("#95663c"), Color("#95663c"), Color("#d7aa65"), Color("#d7aa65")]), Vector3.BACK)
