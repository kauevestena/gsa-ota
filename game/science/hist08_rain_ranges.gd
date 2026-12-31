extends RefCounted
## Original Waterfront practice reference, not live positioning or validation of a drive.
const Avenue := preload("res://campaign/hist_08_reference_map.gd")
const Beacon := preload("res://science/port_works_ranges.gd")
const AREA := "waterfront_rain_avenue"
const COUNT := 31
const SPACING := 10.0
const NORTH_OFFSET := 3.8
const UP := 100.0

static func station_at(east: float) -> int:
	if not is_finite(east):
		return -1
	var distance := clampf((east - Avenue.WEST) / SPACING, 0.0, COUNT - 1)
	var prior := floori(distance)
	var fraction := distance - prior
	return prior + int(fraction > 0.5 or (fraction == 0.5 and prior % 2 == 1))


static func origin(station: int) -> PackedFloat64Array:
	if station < 0 or station >= COUNT:
		return PackedFloat64Array()
	return PackedFloat64Array([Avenue.WEST + station * SPACING, Avenue.NORTH + NORTH_OFFSET, UP])


static func solve(packet: Dictionary, time_s: float) -> Dictionary:
	if packet.get("corridor") != AREA or packet.has("zupt_portal") or not is_finite(time_s):
		return {}
	var station: Variant = packet.get("station")
	if (not (station is float or station is int) or not is_finite(float(station))
			or station != floorf(station) or station < 0 or station >= COUNT):
		return {}
	var anchor := origin(int(station))
	# Same four beacon offsets and binary64 inversion as the original Port
	# worksite, but keep the Waterfront ID, anchors and rejection envelope.
	var front := Beacon._locate(packet.get("front"), anchor)
	var rear := Beacon._locate(packet.get("rear"), anchor)
	if front.is_empty() or rear.is_empty():
		return {}
	var e := front[0] - rear[0]
	var n := front[1] - rear[1]
	var u := front[2] - rear[2]
	var baseline := sqrt(e*e + n*n + u*u)
	if baseline < 1.5 or baseline > 1.7:
		return {}
	var position := PackedFloat64Array([(front[0]+rear[0])*0.5,(front[1]+rear[1])*0.5,(front[2]+rear[2])*0.5])
	if (position[0] < Avenue.WEST - Avenue.APPROACH - 0.1 or position[0] > Avenue.EAST + Avenue.APPROACH + 0.1
			or absf(position[1] - Avenue.NORTH) > Avenue.HALF_WIDTH + 0.1 or position[2] < 97.9 or position[2] > 103.1):
		return {}
	return {"position_enu_m": position, "heading_rad": atan2(n,e), "time_s": time_s}


static func reference_packet() -> Dictionary:
	return {"corridor": AREA,"station": 4,
		"front": {"origin": 2.946733892718014, "east": 4.003652745312299, "north": 4.978494147517445, "up": 5.007956277224195},
		"rear": {"origin": 3.0988466416730898, "east": 5.4278044153724485, "north": 4.566165031991687, "up": 5.09991928871969}}
