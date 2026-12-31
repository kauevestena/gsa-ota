extends "res://street/street_vehicle_procedural.gd"
## Original parked compact service pickup. Its open cargo bed, shorter cab
## and static collision distinguish it from the moving street cars.

const ParkedFactory = preload("res://street/street_parked_factory.gd")

const FOOTPRINT := ParkedFactory.PICKUP_FOOTPRINT
const OCHRE := Color("#a58b56")
const CAB_ENAMEL := Color("#d5c59d")
const SILL := Color("#776343")
# Replaceable dark anti-chip coating along the lower service body.
const LOWER_COAT := Color("#4d534d")
const BED := Color("#464943")
const WINDOW_SEAL := Color("#3c392d")
const BED_START := 0.36
const BED_END := 1.96
const BED_FLOOR := -0.037
const RAIL_HEIGHT := 0.247
const BED_TUB_INSET := 0.530

const PICKUP_ATLAS_BANK := ParkedFactory.PICKUP_ATLAS_BANK
const PICKUP_ATLAS_BYTES := ParkedFactory.PICKUP_ATLAS_BYTES
const PICKUP_ATLAS_PACKED_BYTES := ParkedFactory.PICKUP_ATLAS_PACKED_BYTES
const PICKUP_ATLAS_SOURCE := ParkedFactory.PICKUP_ATLAS_SOURCE
const PICKUP_ATLAS_SAMPLE := ParkedFactory.PICKUP_ATLAS_SAMPLE

static var _pickup_samples: Array = []
var lower_coat_finish := true
var mirror_lens_finish := true


# Round only the parked service pickup; preserve the shared tire profile.
func _wheel_segments(hatch: bool, delivery: bool) -> int:
	return 12 if hatch and not delivery else super._wheel_segments(hatch, delivery)


func make_pickup() -> StaticBody3D:
	if _pickup_samples.is_empty():
		_paint = OCHRE
		_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_pickup_body()
		_pickup_cabin()
		_pickup_bed()
		_pickup_ends()
		for side: float in [-1.0, 1.0]:
			_pickup_mirror(side)
			for axle in AXLES:
				_wheel(side, axle, true)
		_pickup_door_returns()
		_pickup_wipers()
		_pickup_fuel_flap()
		_pickup_plate_marks()
		_surface.index()
		_pickup_samples = _surface.commit_to_arrays()
	return ParkedFactory.build_pickup(_pickup_samples)


static func _vacant_pickup_glass() -> ImageTexture:
	return ParkedFactory._vacant_pickup_glass()


static func _read_pickup_atlas(old: Image, path := PICKUP_ATLAS_BANK) -> PackedByteArray:
	return ParkedFactory._read_pickup_atlas(old, path)


static func _art_digest(data: PackedByteArray) -> String:
	return ParkedFactory._art_digest(data)


static func _build_pickup_atlas_bytes(old: Image) -> PackedByteArray:
	return ParkedFactory._build_pickup_atlas_bytes(old)


static func _pickup_rim_stamp(point: Vector2) -> Color:
	return ParkedFactory._pickup_rim_stamp(point)


func _pickup_body() -> void:
	# Each row is z, half-width and belt height. The short nose tapers
	# into its bumper while the cargo box uses broad square shoulders.
	var sections := PackedVector3Array([
		Vector3(-2.04, 0.713, 0.178), Vector3(-1.86, 0.835, 0.244),
		Vector3(-0.73, 0.864, 0.272), Vector3(BED_START, 0.866, RAIL_HEIGHT),
		Vector3(BED_END, 0.866, RAIL_HEIGHT), Vector3(2.04, 0.818, 0.223)])
	var rows := PackedFloat32Array()
	for row in sections:
		rows.append(row.x)
	for axle in AXLES:
		for fraction: float in [-1.0, -0.83, -0.46, 0.0, 0.46, 0.83, 1.0]:
			rows.append(axle + fraction * ARCH_RADIUS)
	rows.sort()
	for side: float in [-1.0, 1.0]:
		var outward := side * Vector3.RIGHT
		# Dark road-facing edge of the textured anti-chip coating.
		var lower_tone := LOWER_COAT.darkened(0.21) if lower_coat_finish else LOWER_COAT
		for index in range(rows.size() - 1):
			var za := rows[index]
			var zb := rows[index + 1]
			var a := _profile(sections, za)
			var b := _profile(sections, zb)
			var top_a := Vector3(a.x * side, a.y, za)
			var top_b := Vector3(b.x * side, b.y, zb)
			var flare_a := _fender_press(za)
			var flare_b := _fender_press(zb)
			var mid_a := Vector3((a.x + 0.016 * flare_a) * side, 0.08 + 0.052 * flare_a, za)
			var mid_b := Vector3((b.x + 0.016 * flare_b) * side, 0.08 + 0.052 * flare_b, zb)
			if maxf(flare_a, flare_b) > 0.0:
				_tinted_quad([mid_a, mid_b, top_b, top_a], PackedColorArray([
					OCHRE.lightened(0.30 * flare_a), OCHRE.lightened(0.30 * flare_b), OCHRE, OCHRE]), outward)
				_tinted_quad([_lower_edge(a, za, side), _lower_edge(b, zb, side), mid_b, mid_a],
					PackedColorArray([lower_tone, lower_tone,
						LOWER_COAT.darkened(0.27 * flare_b), LOWER_COAT.darkened(0.27 * flare_a)]), outward)
			else:
				_quad(mid_a, mid_b, top_b, top_a, OCHRE, outward)
				_tinted_quad([_lower_edge(a, za, side), _lower_edge(b, zb, side), mid_b, mid_a],
					PackedColorArray([lower_tone,lower_tone,LOWER_COAT,LOWER_COAT]),outward)
		_quad(Vector3(side * 0.869, 0.056, -0.68), Vector3(side * 0.869, 0.056, 0.24),
			Vector3(side * 0.869, 0.087, 0.24), Vector3(side * 0.869, 0.087, -0.68), TRIM, outward)
		_quad(Vector3(side * 0.869, 0.087, 0.203), Vector3(side * 0.869, 0.087, 0.227),
			Vector3(side * 0.869, 0.242, 0.219), Vector3(side * 0.869, 0.242, 0.195),
			SILL.darkened(0.27), outward)
		# A worn pressed pull: retain its original outline and two faces.
		# Light catches the top edge while the underside stays inside the recess.
		_tinted_quad([Vector3(side * 0.869, 0.164, 0.005), Vector3(side * 0.869, 0.164, 0.153),
			Vector3(side * 0.869, 0.193, 0.153), Vector3(side * 0.869, 0.193, 0.005)],
			PackedColorArray([Color("#404038"), Color("#353630"), Color("#77786c"), Color("#aaa692")]), outward)
	_pickup_bonnet(sections)
	_quad(Vector3(-0.72, -0.247, -1.86), Vector3(0.72, -0.247, -1.86),
		Vector3(0.72, -0.247, 1.94), Vector3(-0.72, -0.247, 1.94), TRIM, Vector3.DOWN)


# Lift and round the existing middle crease around the tires. The
# outer belt, tire-cut edge and triangle count remain stock.
func _fender_press(z: float) -> float:
	var distance := minf(absf(z - AXLES[0]), absf(z - AXLES[1]))
	return 1.0 - smoothstep(0.0, 0.52, distance)


func _pickup_bonnet(sections: PackedVector3Array) -> void:
	# Reallocate the old wheel-arched deck's forty triangles to a broad
	# pressed center and shoulders. Keep the original fender edge profile
	# and blend the press to zero at the nose and the glass sill.
	var along := PackedFloat32Array([-2.04, -1.86, -1.43, -0.87, -0.73, BED_START])
	var press := PackedFloat32Array([0.0, 0.004, 0.039, 0.0, 0.0, 0.0])
	var across := PackedFloat32Array([0.0, 0.57, 1.0])
	var shape := PackedFloat32Array([1.0, 0.88, 0.0])
	var paint := OCHRE.lightened(0.04)
	var pressed_paint := Color("#cfc3a4")
	for side: float in [-1.0, 1.0]:
		var points := PackedVector3Array()
		var tones := PackedColorArray()
		for row in along.size():
			var edge := _profile(sections, along[row])
			for column in across.size():
				var x := edge.x * across[column] * side
				var y := edge.y + 0.014 * (1.0 - across[column]) + press[row] * shape[column]
				points.append(Vector3(x, y, along[row]))
				var reveal := smoothstep(0.0, 0.039, press[row]) * shape[column]
				tones.append(paint.lerp(pressed_paint, reveal * 0.51))
		for row in along.size() - 1:
			for column in across.size() - 1:
				var a := row * across.size() + column
				var b := a + across.size()
				_tinted_quad([points[a], points[a + 1], points[b + 1], points[b]],
					PackedColorArray([tones[a], tones[a + 1], tones[b + 1], tones[b]]), Vector3.UP)


func _pickup_cabin() -> void:
	var lower := PackedVector3Array([Vector3(-0.765, 0.263, -0.87), Vector3(0.765, 0.263, -0.87),
		Vector3(0.765, 0.252, BED_START), Vector3(-0.765, 0.252, BED_START)])
	var upper := PackedVector3Array([Vector3(-0.628, 0.866, -0.465), Vector3(0.628, 0.866, -0.465),
		Vector3(0.628, 0.833, 0.284), Vector3(-0.628, 0.833, 0.284)])
	_pickup_pressed_roof(upper)
	for edge in 4:
		var next := (edge + 1) % 4
		var outward: Vector3 = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][edge]
		var pane: Glass.Pane = [Glass.Pane.FRONT, Glass.Pane.SIDE_REAR,
			Glass.Pane.REAR, Glass.Pane.SIDE_REAR][edge]
		_pickup_window(lower[edge], lower[next], upper[next], upper[edge], outward, pane, edge == 3)


# The original cab side has a shallow pressed door return below the
# existing trim. Follow the tapered lower body rather than drawing a
# floating rectangular panel. The black gap and quiet worn edge share
# the original opaque material and fit entirely inside the shell envelope.
func _door_return_point(side: float, y: float, z: float) -> Vector3:
	var width := lerpf(0.864, 0.866, inverse_lerp(-0.73, BED_START, z))
	var inset := 0.049 * (0.08 - y) / 0.355
	return Vector3(side * (width - inset + 0.0021), y, z)


func _pickup_door_returns() -> void:
	var gap := LOWER_COAT.darkened(0.48)
	var edge := LOWER_COAT.lightened(0.16)
	for side: float in [-1.0, 1.0]:
		var outward := side * Vector3.RIGHT
		for z: float in [-0.645, 0.216]:
			_tinted_quad([_door_return_point(side, -0.205, z - 0.011),
				_door_return_point(side, -0.205, z + 0.011),
				_door_return_point(side, 0.055, z + 0.011),
				_door_return_point(side, 0.055, z - 0.011)],
				PackedColorArray([gap, edge, edge, gap]), outward)
		_tinted_quad([_door_return_point(side, -0.226, -0.656),
			_door_return_point(side, -0.226, 0.227),
			_door_return_point(side, -0.205, 0.227),
			_door_return_point(side, -0.205, -0.656)],
			PackedColorArray([gap, gap, edge, edge]), outward)


func _pickup_mirror(side: float) -> void:
	# Boxy period utility housing on a short angled door stem. The tip
	# stays inside both the tire envelope and the fixed parked collider.
	var outward := Vector3.RIGHT * side
	var inner := 0.789 * side
	var tip := 0.928 * side
	var front := PackedVector3Array([Vector3(inner, 0.338, -0.769),
		Vector3(tip, 0.355, -0.747), Vector3(tip, 0.438, -0.747), Vector3(inner, 0.451, -0.769)])
	var back := PackedVector3Array([Vector3(inner, 0.332, -0.654),
		Vector3(tip, 0.350, -0.670), Vector3(tip, 0.441, -0.670), Vector3(inner, 0.454, -0.654)])
	var case_color := Color("#565751")
	if mirror_lens_finish:
		# Round the forward plastic shell within the original mirror case.
		var front_center := (front[0]+front[1]+front[2]+front[3])*0.25
		var cap := PackedVector3Array()
		for corner in front:
			cap.append(corner.lerp(front_center,0.18)+Vector3.FORWARD*0.004)
		for i in 4:
			var j := (i+1)%4
			var edge_tone := case_color.darkened(0.12) if i==0 else case_color.lightened(0.10)
			_quad(front[i],front[j],cap[j],cap[i],edge_tone,Vector3.FORWARD)
		_tinted_quad(cap, PackedColorArray([case_color.darkened(.05),case_color.darkened(.05),
			case_color.lightened(.14),case_color.lightened(.14)]),Vector3.FORWARD)
	else:
		_quad(front[0], front[1], front[2], front[3], case_color, Vector3.FORWARD)
	if mirror_lens_finish:
		# Give the existing housing a real dark rubber lip and recessed
		# glass, retaining its outer silhouette and the unchanged door stem.
		var center := (back[0]+back[1]+back[2]+back[3])*0.25
		var lens := PackedVector3Array()
		for corner in back:
			lens.append(corner.lerp(center,0.20)+Vector3.FORWARD*0.006)
		for i in 4:
			var j := (i+1)%4
			_quad(back[i],back[j],lens[j],lens[i], WINDOW_SEAL.darkened(0.18),Vector3.BACK)
		_tinted_quad(lens, PackedColorArray([Color("#4e6260"),Color("#596b65"),
			Color("#a4b3ac"),Color("#8b9b91")]),Vector3.BACK)
	else:
		_tinted_quad([back[0], back[1], back[2], back[3]],
			PackedColorArray([Color("#555c56"), Color("#555c56"), Color("#999f92"), Color("#999f92")]), Vector3.BACK)
	_quad(front[1], back[1], back[2], front[2], case_color.darkened(0.10), outward)
	_quad(front[3], front[2], back[2], back[3], case_color.lightened(0.23), Vector3.UP)
	_quad(back[0], back[1], front[1], front[0], TRIM, Vector3.DOWN)
	_quad(front[0], front[3], back[3], back[0], case_color, -outward)
	_quad(Vector3(side * 0.726, 0.269, -0.744), Vector3(inner, 0.350, -0.751),
		Vector3(inner, 0.350, -0.691), Vector3(side * 0.726, 0.269, -0.684), TRIM, Vector3.UP)
	_quad(Vector3(side * 0.729, 0.259, -0.739), Vector3(inner, 0.332, -0.748),
		Vector3(inner, 0.332, -0.695), Vector3(side * 0.729, 0.259, -0.686), TRIM, Vector3.DOWN)


func _pickup_window(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		outward: Vector3, pane: Glass.Pane, mirror: bool) -> void:
	# Keep the original pane and its atlas mapping. In the surrounding
	# steel, split off a separate rubber seal instead of painting one
	# thick painted frame from the glass all the way to the cab edge.
	const SIDE_INSET := 0.119
	var lo_a := a.lerp(b, SIDE_INSET).lerp(d.lerp(c, SIDE_INSET), 0.12)
	var lo_b := b.lerp(a, SIDE_INSET).lerp(c.lerp(d, SIDE_INSET), 0.12)
	var hi_a := d.lerp(c, SIDE_INSET).lerp(a.lerp(b, SIDE_INSET), 0.09)
	var hi_b := c.lerp(d, SIDE_INSET).lerp(b.lerp(a, SIDE_INSET), 0.09)
	var seal_lo_a := lo_a.lerp(a, 0.32)
	var seal_lo_b := lo_b.lerp(b, 0.32)
	var seal_hi_a := hi_a.lerp(d, 0.32)
	var seal_hi_b := hi_b.lerp(c, 0.32)
	_quad(a, b, seal_lo_b, seal_lo_a, TRIM, outward)
	_quad(a, seal_lo_a, seal_hi_a, d, CAB_ENAMEL.darkened(0.055), outward)
	_quad(seal_lo_b, b, c, seal_hi_b, CAB_ENAMEL.darkened(0.055), outward)
	_quad(seal_hi_a, seal_hi_b, c, d, CAB_ENAMEL.lightened(0.055), outward)
	_quad(seal_lo_a, seal_lo_b, lo_b, lo_a, WINDOW_SEAL, outward)
	_quad(seal_lo_a, lo_a, hi_a, seal_hi_a, WINDOW_SEAL, outward)
	_quad(lo_b, seal_lo_b, seal_hi_b, hi_b, WINDOW_SEAL, outward)
	_quad(hi_a, hi_b, seal_hi_b, seal_hi_a, WINDOW_SEAL, outward)
	var ta := Glass.texcoord(pane, Vector2(0, 1), mirror)
	var tb := Glass.texcoord(pane, Vector2(1, 1), mirror)
	var tc := Glass.texcoord(pane, Vector2(1, 0), mirror)
	var td := Glass.texcoord(pane, Vector2(0, 0), mirror)
	_triangle(lo_a, lo_b, hi_b, Color.WHITE, outward, ta, tb, tc)
	_triangle(lo_a, hi_b, hi_a, Color.WHITE, outward, ta, tc, td)


func _pickup_wipers() -> void:
	# Keep both parked arms inside the pickup's raked front glass. The
	# append-only opaque faces do not touch any UV, material or collider.
	for x: float in [-0.46, 0.01]:
		var heel := Vector2(x, 0.353)
		var joint := heel + Vector2(0.16, 0.076)
		_pickup_wiper_strip(heel, joint, 0.023, 0.006, Color("#586052"))
		_pickup_wiper_strip(joint + Vector2(-0.126, -0.012), joint + Vector2(0.24, 0.015),
			0.029, 0.009, Color("#656960"))


func _pickup_wiper_strip(a: Vector2, b: Vector2, width: float, proud: float, tone: Color) -> void:
	var edge := (b - a).orthogonal().normalized() * width * 0.5
	var points := PackedVector3Array()
	for p: Vector2 in [a - edge, b - edge, b + edge, a + edge]:
		var z := lerpf(-0.87, -0.465, inverse_lerp(0.263, 0.866, p.y))
		points.append(Vector3(p.x, p.y, z - proud))
	var outward := Vector3(0, 0.405, -0.603).normalized()
	_quad(points[0], points[1], points[2], points[3], tone, outward)


func _pickup_pressed_roof(eaves: PackedVector3Array) -> void:
	# A shallow rounded pressing with a lighter enamel return into the window frame.
	# The old glass attachment edges stay put; the press rises within the
	# parked collision parcel, without moving any window or bed geometry.
	var rows := PackedFloat32Array([0.0, 0.14, 0.53, 0.87, 1.0])
	var across := PackedFloat32Array([0.0, 0.13, 0.50, 0.87, 1.0])
	var crown := PackedFloat32Array([0.0, 0.016, 0.026, 0.018, 0.0])
	var shoulder := PackedFloat32Array([0.0, 0.61, 1.0, 0.61, 0.0])
	var points := PackedVector3Array()
	var tones := PackedColorArray()
	for row in rows.size():
		var left := eaves[0].lerp(eaves[3], rows[row])
		var right := eaves[1].lerp(eaves[2], rows[row])
		for lane in across.size():
			var height := crown[row] * shoulder[lane]
			points.append(left.lerp(right, across[lane]) + Vector3.UP * height)
			tones.append(CAB_ENAMEL.lightened(0.038 + 0.110 * height / 0.026))
	for row in rows.size() - 1:
		for lane in across.size() - 1:
			var start := row * across.size() + lane
			var back := start + across.size()
			_tinted_quad([points[start], points[start + 1], points[back + 1], points[back]],
				PackedColorArray([tones[start], tones[start + 1], tones[back + 1], tones[back]]), Vector3.UP)


func _bed_rail_tones() -> PackedColorArray:
	# The exposed outer lip is sun-faded; the cargo edge retains a
	# darker cap. Keep the painted bedside, tailgate and open tub intact.
	var exposed := Color("#82745d")
	var inner := Color("#4c5149")
	return PackedColorArray([exposed, exposed, inner, inner])


func _pickup_bed() -> void:
	# The actual cargo floor sits 28 cm below the rails. Contrasting steel
	# ribs and the shut tailgate read from the unmodified chase camera.
	for side: float in [-1.0, 1.0]:
		_tinted_quad([
			Vector3(side * 0.866, RAIL_HEIGHT, BED_START), Vector3(side * 0.866, RAIL_HEIGHT, BED_END),
			Vector3(side * 0.72, RAIL_HEIGHT, BED_END), Vector3(side * 0.72, RAIL_HEIGHT, BED_START),
		], _bed_rail_tones(), Vector3.UP)
		_quad(Vector3(side * 0.72, RAIL_HEIGHT, BED_START), Vector3(side * 0.72, RAIL_HEIGHT, BED_END),
			Vector3(side * 0.68, BED_FLOOR, BED_END), Vector3(side * 0.68, BED_FLOOR, BED_START),
			BED.lightened(0.065), -side * Vector3.RIGHT)
	_quad(Vector3(-0.68, BED_FLOOR, BED_START), Vector3(0.68, BED_FLOOR, BED_START),
		Vector3(0.68, BED_FLOOR, BED_END), Vector3(-0.68, BED_FLOOR, BED_END), BED, Vector3.UP)
	_flat_panel(-0.68, 0.68, BED_FLOOR, RAIL_HEIGHT, BED_START + 0.003, BED, Vector3.BACK)
	_flat_panel(-0.719, 0.719, BED_FLOOR, RAIL_HEIGHT, BED_END, BED.lightened(0.05), Vector3.FORWARD)
	_quad(Vector3(-0.866, RAIL_HEIGHT, BED_END), Vector3(0.866, RAIL_HEIGHT, BED_END),
		Vector3(0.818, 0.223, 2.04), Vector3(-0.818, 0.223, 2.04), OCHRE, Vector3.UP)
	for x: float in [-0.49, -0.295, -0.10, 0.10, 0.295, 0.49]:
		_quad(Vector3(x - 0.022, BED_FLOOR + 0.003, BED_START + 0.044),
			Vector3(x + 0.022, BED_FLOOR + 0.003, BED_START + 0.044),
			Vector3(x + 0.022, BED_FLOOR + 0.003, BED_END - 0.047),
			Vector3(x - 0.022, BED_FLOOR + 0.003, BED_END - 0.047), BED.lightened(0.13), Vector3.UP)

	for side: float in [-1.0, 1.0]:
		_pickup_wheel_tub(side)

	_pickup_chest()
	_pickup_cab_guard()


func _pickup_cab_guard() -> void:
	# Low, bolted commercial load guard inside the stock bed and cab height.
	var tint := Color("#4a5049")
	for side in [-1.0, 1.0]:
		_guard_tube(Vector3(0.67 * side, RAIL_HEIGHT + .002, .447),
			Vector3(0.584 * side, .647, .426), .039, tint)
	_guard_tube(Vector3(-.61, .647, .426), Vector3(.61, .647, .426), .043, tint)


func _guard_tube(from: Vector3, to: Vector3, half: float, tint: Color) -> void:
	var axis := (to - from).normalized()
	var across := axis.cross(Vector3.BACK).normalized()
	var depth := across.cross(axis).normalized()
	var corners := [across + depth, -across + depth, -across - depth, across - depth]
	for i in 4:
		var next := (i+1) % 4
		var a: Vector3 = corners[i] * half
		var b: Vector3 = corners[next] * half
		var outward := (a+b).normalized()
		_quad(from+a, from+b, to+b, to+a, tint.lightened(0.13 * maxf(0.0, outward.y)), outward)
	_quad(from + corners[0]*half, from + corners[1]*half, from + corners[2]*half, from + corners[3]*half, tint, -axis)
	_quad(to + corners[0]*half, to + corners[1]*half, to + corners[2]*half, to + corners[3]*half, tint, axis)


func _pickup_wheel_tub(side: float) -> void:
	# The rear wheel passes slightly above the floor. Give its travel
	# space a pressed steel cover inside the rails, not a raised flat box.
	# Both ends land on the original floor and the outer edge meets the
	# existing sloped bed wall. The center ribbed load lane stays clear.
	var stations := PackedVector2Array([
		Vector2(-0.38, 0.0), Vector2(-0.29, 0.085), Vector2(-0.16, 0.147),
		Vector2(0.0, 0.168), Vector2(0.16, 0.147), Vector2(0.29, 0.085), Vector2(0.38, 0.0),
	])
	var axle := AXLES[1]
	for i in stations.size() - 1:
		var a := stations[i]
		var b := stations[i+1]
		var za: float = axle + a.x
		var zb: float = axle + b.x
		var ya := BED_FLOOR + a.y
		var yb := BED_FLOOR + b.y
		var inner_a := Vector3(side * BED_TUB_INSET, ya, za)
		var inner_b := Vector3(side * BED_TUB_INSET, yb, zb)
		var outer_a := Vector3(side * lerpf(0.68, 0.72, a.y / (RAIL_HEIGHT - BED_FLOOR)), ya, za)
		var outer_b := Vector3(side * lerpf(0.68, 0.72, b.y / (RAIL_HEIGHT - BED_FLOOR)), yb, zb)
		var carry := Vector3(0.0, b.x-a.x, a.y-b.y).normalized()
		_quad(inner_a, inner_b, outer_b, outer_a, BED.lightened(0.24), carry)
		var floor_a := Vector3(inner_a.x, BED_FLOOR, za)
		var floor_b := Vector3(inner_b.x, BED_FLOOR, zb)
		var flank := BED.darkened(0.23)
		if i == 0:
			_triangle(floor_a, floor_b, inner_b, flank, -side * Vector3.RIGHT)
		elif i == stations.size() - 2:
			_triangle(floor_a, floor_b, inner_a, flank, -side * Vector3.RIGHT)
		else:
			_quad(floor_a, floor_b, inner_b, inner_a, flank, -side * Vector3.RIGHT)



func _pickup_chest() -> void:
	# A compact off-center toolbox against the cab-side bulkhead. The bed remains
	# open behind it, and the eight triangles fit inside the stock parcel.
	var graphite := Color("#414641")
	var pressed_edge := Color("#737970")
	var dull_lid := Color("#838578")
	var bottom := BED_FLOOR + 0.001
	var front := BED_START + 0.003
	var foot_a := Vector3(-0.618, bottom, front)
	var foot_b := Vector3(0.128, bottom, front)
	var foot_c := Vector3(0.128, bottom, 0.736)
	var foot_d := Vector3(-0.618, bottom, 0.736)
	var a := Vector3(-0.597, 0.266, front)
	var b := Vector3(0.105, 0.266, front)
	var c := Vector3(0.105, 0.251, 0.712)
	var d := Vector3(-0.597, 0.251, 0.712)
	_tinted_quad([a, b, c, d], PackedColorArray([dull_lid, dull_lid, pressed_edge, pressed_edge]), Vector3.UP)
	_tinted_quad([foot_d, foot_c, c, d],
		PackedColorArray([graphite, graphite, pressed_edge, pressed_edge]), Vector3.BACK)
	_quad(foot_b, foot_c, c, b, graphite, Vector3.RIGHT)
	_quad(foot_d, foot_a, a, d, graphite, Vector3.LEFT)
	# Two dull spring catches sit on the shut face of this service chest,
	# inside the bed and below the lid. Nothing new protrudes from the load.
	for x: float in [-0.46, -0.03]:
		_chest_catch(x, 0.126, 0.224, 0.128, 0.002, bottom, Color("#303632"))
		_chest_catch(x, 0.149, 0.210, 0.076, 0.004, bottom, Color("#838e81"))


func _chest_catch(x: float, lower: float, upper: float, width: float,
		proud: float, floor_y: float, tint: Color) -> void:
	var low_z := lerpf(0.736, 0.712, inverse_lerp(floor_y, 0.251, lower)) + proud
	var high_z := lerpf(0.736, 0.712, inverse_lerp(floor_y, 0.251, upper)) + proud
	_quad(Vector3(x - width * 0.5, lower, low_z), Vector3(x + width * 0.5, lower, low_z),
		Vector3(x + width * 0.5, upper, high_z), Vector3(x - width * 0.5, upper, high_z),
		tint, Vector3.BACK)


# A single stamped fuel filler lid on the driver-side bed wall just ahead
# of the rear arch. The dark seal and narrow painted edge sit within 3 mm
# of the existing flat body. Keep both wheel openings and collision unchanged.
func _pickup_fuel_flap() -> void:
	var outline := PackedVector2Array([
		Vector2(0.468, 0.095), Vector2(0.652, 0.095),
		Vector2(0.664, 0.107), Vector2(0.664, 0.211),
		Vector2(0.652, 0.223), Vector2(0.468, 0.223),
		Vector2(0.456, 0.211), Vector2(0.456, 0.107)])
	var edge := PackedVector3Array()
	var inset := PackedVector3Array()
	for q in outline:
		edge.append(Vector3(-0.8673, q.y, q.x))
		var inner := q.lerp(Vector2(0.560, 0.159), 0.14)
		inset.append(Vector3(-0.869, inner.y, inner.x))
	for i in outline.size():
		var next := (i + 1) % outline.size()
		var outer_tone := OCHRE.darkened(0.50 if i < 3 else 0.38)
		var inner_tone := OCHRE.darkened(0.20 if i < 3 else 0.05)
		_tinted_quad([edge[i], edge[next], inset[next], inset[i]],
			PackedColorArray([outer_tone, outer_tone, inner_tone, inner_tone]), Vector3.LEFT)
	for i in range(1, inset.size() - 1):
		var a := inset[0]
		var b := inset[i]
		var c := inset[i + 1]
		var tone := OCHRE.lightened(0.055 * smoothstep(0.106, 0.213, a.y))
		_triangle(a, b, c, tone, Vector3.LEFT, Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV,
			OCHRE.lightened(0.055 * smoothstep(0.106, 0.213, c.y)),
			OCHRE.lightened(0.055 * smoothstep(0.106, 0.213, b.y)))


func _pickup_ends() -> void:
	_flat_panel(-0.713, 0.713, -0.187, 0.177, -2.041, SILL, Vector3.FORWARD)
	_pickup_tailgate()
	# A shallow pressed steel apron. Reuse the original two nose faces,
	# retaining the topmost front extent and tapering both lower corners.
	_tinted_quad([Vector3(-0.646, -0.165, -2.052), Vector3(0.646, -0.165, -2.052),
		Vector3(0.713, -0.066, -2.058), Vector3(-0.713, -0.066, -2.058)],
		PackedColorArray([Color("#343732"), Color("#343732"), Color("#78766a"), Color("#78766a")]),
		Vector3.FORWARD)
	_pickup_rear_step()
	_pickup_grille()
	_flat_panel(-0.141, 0.141, -0.046, 0.023, 2.049, Color("#a6a391"), Vector3.BACK)
	for side: float in [-1.0, 1.0]:
		_pickup_lamp_seal(side)
		# A small value gradient reads as patterned, unlit glass instead of
		# a flat cream marker. Keep the original lens rectangle and finish.
		var lens_shade := Color("#969386")
		var lens_crest := Color("#c8bea4")
		_tinted_quad([Vector3(side * 0.414, 0.014, -2.048), Vector3(side * 0.635, 0.014, -2.048),
			Vector3(side * 0.635, 0.124, -2.048), Vector3(side * 0.414, 0.124, -2.048)],
			PackedColorArray([lens_shade, lens_shade, lens_crest, lens_crest]), Vector3.FORWARD)
		_flat_panel(side * 0.653, side * 0.693, 0.014, 0.108, -2.049, Color("#c28b52"), Vector3.FORWARD)
		_pickup_rear_lenses(side)


# Fictional São Datum fleet mark. Reuse the opaque body batch and the
# exact original rear plate instead of adding a texture or a draw node.
func _pickup_plate_marks() -> void:
	var letters := [
		["111","100","111","001","111"], # S
		["110","101","101","101","110"], # D
		["101","101","111","001","001"], # 4
		["110","001","111","100","111"], # 2
	]
	const CELL_X := 0.0128
	const CELL_Y := 0.0086
	const START_X := -0.1024
	const TOP_Y := 0.010
	const DEPTH := 2.050
	var ink := Color("#4b4e43")
	for glyph in letters.size():
		var x := START_X + glyph * CELL_X * 4.0 + (CELL_X if glyph >= 2 else 0.0)
		for row in 5:
			var bits: String = letters[glyph][row]
			var column := 0
			while column < 3:
				if bits[column] != "1":
					column += 1
					continue
				var first := column
				while column < 3 and bits[column] == "1":
					column += 1
				_flat_panel(x + CELL_X * first, x + CELL_X * column,
					TOP_Y - CELL_Y * (row + 1), TOP_Y - CELL_Y * row, DEPTH, ink, Vector3.BACK)
	# Two dark steel fasteners remain within the stock plate face.
	for side: float in [-1.0, 1.0]:
		_flat_panel(side * 0.121 - 0.004, side * 0.121 + 0.004, 0.011, 0.017,
			DEPTH, Color("#76786b"), Vector3.BACK)


func _pickup_rear_lenses(side: float) -> void:
	# Darker lower edges and a pale upper shoulder suggest molded,
	# unlit lenses. The original lens planes and atlas UVs stay put.
	var red_shadow := Color("#74392f")
	var red_lip := Color("#b8634e")
	_tinted_quad([Vector3(side * 0.627, -0.036, 2.046), Vector3(side * 0.776, -0.036, 2.046),
		Vector3(side * 0.776, 0.120, 2.046), Vector3(side * 0.627, 0.120, 2.046)],
		PackedColorArray([red_shadow, red_shadow, red_lip, red_lip]), Vector3.BACK)
	var amber_shadow := Color("#9f633d")
	var amber_lip := Color("#c99855")
	_tinted_quad([Vector3(side * 0.644, 0.096, 2.049), Vector3(side * 0.777, 0.096, 2.049),
		Vector3(side * 0.777, 0.147, 2.049), Vector3(side * 0.644, 0.147, 2.049)],
		PackedColorArray([amber_shadow, amber_shadow, amber_lip, amber_lip]), Vector3.BACK)


# Dark rubber seats the unlit sealed beam in its metal fascia. The
# lens and amber marker stay distinct and in their original planes.
func _pickup_lamp_seal(side: float) -> void:
	var strips := [
		Rect2(0.382, -0.013, 0.268, 0.027), Rect2(0.382, 0.124, 0.268, 0.028),
		Rect2(0.382, 0.014, 0.032, 0.110), Rect2(0.635, 0.014, 0.015, 0.110),
	]
	var tones := [Color("#50534c"), Color("#383b35"), Color("#3f423b"), Color("#3f423b")]
	for i in strips.size():
		var r: Rect2 = strips[i]
		_flat_panel(side*r.position.x, side*r.end.x, r.position.y, r.end.y, -2.046, tones[i], Vector3.FORWARD)


func _pickup_rear_step() -> void:
	# Turn the old flat rear bar toward the wheel arches at both ends.
	# The low steel face stays below the shut tailgate and its plate.
	var face_lower := Color("#3d443c")
	var face_upper := Color("#787d6e")
	var top := Color("#666e61")
	var z := 2.058
	_tinted_quad([Vector3(-0.61, -0.159, z), Vector3(0.61, -0.159, z),
		Vector3(0.64, -0.082, z), Vector3(-0.64, -0.082, z)],
		PackedColorArray([face_lower, face_lower, face_upper, face_upper]), Vector3.BACK)
	_quad(Vector3(-0.64, -0.082, z), Vector3(0.64, -0.082, z),
		Vector3(0.64, -0.082, 2.036), Vector3(-0.64, -0.082, 2.036), top, Vector3.UP)
	for side: float in [-1.0, 1.0]:
		var corner_lower := Color("#373e37")
		var corner_upper := Color("#626c5f")
		_tinted_quad([Vector3(0.61 * side, -0.159, z), Vector3(0.78 * side, -0.153, 1.975),
			Vector3(0.80 * side, -0.087, 1.977), Vector3(0.64 * side, -0.082, z)],
			PackedColorArray([face_lower, corner_lower, corner_upper, face_upper]),
			Vector3.BACK + Vector3.RIGHT * (0.45 * side))


func _pickup_grille() -> void:
	# A broad slatted steel insert, separate from both lamp clusters and
	# the pressed bumper. The strips meet edge to edge on the same skin.
	var rows := PackedFloat32Array([-0.013, 0.012, 0.037, 0.058, 0.082, 0.105, 0.131, 0.151])
	var half_widths := PackedFloat32Array([0.340, 0.374, 0.389, 0.389, 0.389, 0.389, 0.374, 0.340])
	var depths := PackedFloat32Array([-2.048, -2.049, -2.052, -2.052, -2.049, -2.052, -2.049, -2.048])
	var tones := PackedColorArray([Color("#303630"), Color("#777c6e"), Color("#2b312c"),
		Color("#a0a190"), Color("#2d322c"), Color("#858a7c"), Color("#343931")])
	for row in tones.size():
		_quad(Vector3(-half_widths[row], rows[row], depths[row]),
			Vector3(half_widths[row], rows[row], depths[row]),
			Vector3(half_widths[row + 1], rows[row + 1], depths[row + 1]),
			Vector3(-half_widths[row + 1], rows[row + 1], depths[row + 1]), tones[row], Vector3.FORWARD)


func _pickup_tailgate() -> void:
	# A shallow stamping in the shut outer skin, not in the open cargo bed.
	# Frame endpoints join the old body; recess and pull stop behind them.
	var frame := PackedVector3Array([
		Vector3(-0.817, -0.189, 2.041), Vector3(0.817, -0.189, 2.041),
		Vector3(0.817, 0.223, 2.041), Vector3(-0.817, 0.223, 2.041)])
	var shoulder := PackedVector3Array([
		Vector3(-0.583, 0.028, 2.041), Vector3(0.583, 0.028, 2.041),
		Vector3(0.583, 0.208, 2.041), Vector3(-0.583, 0.208, 2.041)])
	var inset := PackedVector3Array([
		Vector3(-0.523, 0.053, 2.018), Vector3(0.523, 0.053, 2.018),
		Vector3(0.523, 0.179, 2.018), Vector3(-0.523, 0.179, 2.018)])
	var tone := OCHRE.darkened(0.10)
	var returns := PackedColorArray([tone.lightened(0.015), tone.darkened(0.055),
		tone.darkened(0.115), tone.darkened(0.055)])
	# The outer stamped sheet catches light on the top rim. The narrow
	# inner lip rolls toward the existing recess; keep every face in place.
	var outer := PackedColorArray([Color("#846d48"), Color("#846d48"),
		Color("#b19a6b"), Color("#b19a6b")])
	var inner := PackedColorArray([Color("#786344"), Color("#786344"),
		Color("#a28b60"), Color("#a28b60")])
	for edge in 4:
		var next := (edge + 1) % 4
		_tinted_quad([frame[edge], frame[next], shoulder[next], shoulder[edge]],
			PackedColorArray([outer[edge], outer[next], inner[next], inner[edge]]), Vector3.BACK)
		_quad(shoulder[edge], shoulder[next], inset[next], inset[edge], returns[edge], Vector3.BACK)
	# Warm enamel inset on the stamped steel. The underside of the panel
	# keeps more of the original ochre as it rolls toward the step.
	var lower_enamel := Color("#8e7550")
	var upper_enamel := Color("#b9a57c")
	_tinted_quad([inset[0], inset[1], inset[2], inset[3]],
		PackedColorArray([lower_enamel, lower_enamel, upper_enamel, upper_enamel]), Vector3.BACK)
	_tinted_quad([Vector3(-0.117, 0.130, 2.025), Vector3(0.117, 0.130, 2.025),
		Vector3(0.117, 0.157, 2.025), Vector3(-0.117, 0.157, 2.025)],
		PackedColorArray([Color("#49453b"), Color("#49453b"), Color("#97917b"), Color("#97917b")]), Vector3.BACK)
