extends RefCounted
## Canonical D-14 original L4 pattern. Pure geometry, not acquisition or QC.
## Sensor frame: X forward, Y left, Z up. Preserve binary64 coordinates.
const SAMPLES_PER_LINE := 100
const LINES_PER_SECOND := 10
const ELEVATION_RAD := -0.15
const RANGE_M := 50.0
const RANGE_SIGMA_M := 0.02

static func beam(index: int) -> Dictionary:
	if index < 0 or index >= SAMPLES_PER_LINE:
		return {}
	var azimuth := (float(index) / float(SAMPLES_PER_LINE - 1) - 0.5) * PI
	var ce := cos(ELEVATION_RAD)
	var x := ce * cos(azimuth)
	var y := ce * sin(azimuth)
	var z := sin(ELEVATION_RAD)
	var norm := sqrt(x*x + y*y + z*z)
	return {"sample_index":index, "azimuth_rad":azimuth, "elevation_rad":ELEVATION_RAD,
		"direction_lidar":PackedFloat64Array([x/norm,y/norm,z/norm])}

static func pattern() -> Array[Dictionary]:
	var rays: Array[Dictionary] = []
	for index in SAMPLES_PER_LINE:
		rays.append(beam(index))
	return rays
