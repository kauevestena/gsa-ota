extends RefCounted
## Synthetic acquisition only. Reconstruction receives pixels and a camera
## pose, not scene or check coordinates.

const Camera := preload("res://science/camera_kernel.gd")
const CALIBRATION_ID := "facade-standard-v1"
const INTRINSICS := {"width": 320, "height": 240, "fx": 160.0, "fy": 160.0,
	"cx": 160.0, "cy": 120.0, "k1": 0.0, "k2": 0.0}
const PLATFORM := "level-north"
const EXPOSURE_S := 1.0 / 125.0
const MAX_BLUR_PX := 2.0

# Bounds are sufficient for this exact fixed pinhole: normalized image
# coordinates are bounded by (1, .75), and zero distortion makes every
# finite in-frame pixel invertible. A different calibration uses the
# complete inverse and does not inherit this shortcut.
const BOUNDS_ONLY_PIXEL_CHECK := INTRINSICS == {
	"width": 320, "height": 240, "fx": 160.0, "fy": 160.0,
	"cx": 160.0, "cy": 120.0, "k1": 0.0, "k2": 0.0,
}


static func accepts_pixel(pixel: Variant) -> bool:
	if BOUNDS_ONLY_PIXEL_CHECK:
		return Camera._valid_vector(pixel, 2) and Camera._inside(INTRINSICS, pixel[0], pixel[1])
	return not Camera.ray(INTRINSICS, pixel).has("reason")


static func capture(id: String, feature: String, center: Array, origin: Array,
		velocity: Array, sample_time_s: float) -> Dictionary:
	var sample := _sample(center, origin, velocity)
	if sample.has("reason"):
		return sample
	# Each 2x2 panel shares its nine corner samples. Reuse them only
	# when the half-metre arithmetic is exact (the original level's small
	# integer panel centres). Nonintegral/general inputs keep the old path.
	var share: bool = absf(center[0]) < 1e6 and absf(center[2]) < 1e6 \
		and center[0] == floorf(center[0]) and center[2] == floorf(center[2])
	var cells := _visible_cells_shared(center, origin, velocity) if share else _visible_cells_original(center, origin, velocity)
	return {"id": id, "feature": feature, "center_enu_m": origin.duplicate(),
		"pixel": sample.pixel, "cells": cells, "blur_px": sample.blur_px, "qualified": true,
		"calibration": CALIBRATION_ID, "orientation": PLATFORM, "time_s": sample_time_s,
		"exposure_s": EXPOSURE_S, "pose_source": "ideal"}



const CELL_OFFSETS := [[0.0, 0.0], [-0.5, -0.5], [-0.5, 0.5], [0.5, -0.5], [0.5, 0.5]]


static func _visible_cells_original(center: Array, origin: Array, velocity: Array) -> Array[int]:
	var cells: Array[int] = []
	for cell in range(4):
		var east: float = center[0] + (cell % 2) - 0.5
		var up: float = center[2] + (0 if cell < 2 else 1) - 0.5
		var visible := true
		for offset in CELL_OFFSETS:
			if _sample([east + offset[0], center[1], up + offset[1]], origin, velocity).has("reason"):
				visible = false
				break
		if visible:
			cells.append(cell + 1)
	return cells


static func _visible_cells_shared(center: Array, origin: Array, velocity: Array) -> Array[int]:
	# Only the existing fixed, distortion-free calibration can use the
	# allocation-free visibility witness. Preserve the general path.
	if not BOUNDS_ONLY_PIXEL_CHECK:
		return _visible_cells_original(center, origin, velocity)
	var forward: float = center[1] - origin[1]
	var vr: float = velocity[0]
	var vd: float = -velocity[2]
	var vf: float = velocity[1]
	# A stationary camera sees the whole panel if both extreme image
	# coordinates on each axis are in frame. All thirteen original
	# samples have the same forward coordinate; projection is monotone
	# along each axis with this fixed pinhole. Within the guarded normal
	# range their incidence cosine is > .62 and their motion blur is zero.
	# For a partial frame, the projected center divides the same two
	# column and two row intervals. Preserve the old path for motion and
	# extreme numbers. The caller only selects this path for exact integer
	# panel centres, so the +/-1 m endpoints equal the original corners.
	if vr == 0.0 and vd == 0.0 and vf == 0.0 and forward >= 1e-150 and forward <= 1e150 \
			and absf(center[0]) < 1e6 and absf(center[2]) < 1e6 \
			and center[0] == floorf(center[0]) and center[2] == floorf(center[2]):
		var u0: float = INTRINSICS.cx + INTRINSICS.fx * ((center[0] - 1.0 - origin[0]) / forward)
		var u1: float = INTRINSICS.cx + INTRINSICS.fx * ((center[0] + 1.0 - origin[0]) / forward)
		var v0: float = INTRINSICS.cy + INTRINSICS.fy * ((origin[2] - (center[2] + 1.0)) / forward)
		var v1: float = INTRINSICS.cy + INTRINSICS.fy * ((origin[2] - (center[2] - 1.0)) / forward)
		if u0 >= 0.0 and u1 < INTRINSICS.width and v0 >= 0.0 and v1 < INTRINSICS.height:
			var all_cells: Array[int] = [1, 2, 3, 4]
			return all_cells
		var um: float = INTRINSICS.cx + INTRINSICS.fx * ((float(center[0]) - origin[0]) / forward)
		var vm: float = INTRINSICS.cy + INTRINSICS.fy * ((origin[2] - float(center[2])) / forward)
		var west: bool = u0 >= 0.0 and um < INTRINSICS.width
		var east: bool = um >= 0.0 and u1 < INTRINSICS.width
		var lower: bool = vm >= 0.0 and v1 < INTRINSICS.height
		var upper: bool = v0 >= 0.0 and vm < INTRINSICS.height
		var partial: Array[int] = []
		if lower:
			if west: partial.append(1)
			if east: partial.append(2)
		if upper:
			if west: partial.append(3)
			if east: partial.append(4)
		return partial
	var corners := PackedInt32Array()
	corners.resize(9)
	corners.fill(-1)
	var cells: Array[int] = []
	for cell in 4:
		var east: float = center[0] + (cell % 2) - 0.5
		var up: float = center[2] + (0 if cell < 2 else 1) - 0.5
		# Preserve center-first and original corner order, including early rejection.
		if not _visible_known_pinhole(east - origin[0], origin[2] - up, forward, vr, vd, vf):
			continue
		var visible := true
		for j in range(1, CELL_OFFSETS.size()):
			var index := (cell % 2) + (1 if j >= 3 else 0) + 3 * ((0 if cell < 2 else 1) + (1 if j % 2 == 0 else 0))
			if corners[index] < 0:
				var offset: Array = CELL_OFFSETS[j]
				corners[index] = int(not _visible_known_pinhole(east + offset[0] - origin[0], origin[2] - (up + offset[1]), forward, vr, vd, vf))
			if corners[index] == 1:
				visible = false
				break
		if visible:
			cells.append(cell + 1)
	return cells


# Same exact bounds, viewing angle and motion-blur decisions as _sample
# for the built-in zero-distortion pinhole. No dictionary/pixel allocation
# is needed for a point whose only output is visible or not.
static func _visible_known_pinhole(right: float, down: float, forward: float,
		velocity_right: float, velocity_down: float, velocity_forward: float) -> bool:
	if not is_finite(right) or not is_finite(down) or not is_finite(forward) or forward <= 0.0:
		return false
	var x := right / forward
	var y := down / forward
	var u: float = INTRINSICS.cx + INTRINSICS.fx * x
	var v: float = INTRINSICS.cy + INTRINSICS.fy * y
	# Any overflowed radial square had normalized coordinates outside
	# the fixed image anyway; all accepted coordinates have finite r².
	if not is_finite(u) or not is_finite(v) or not Camera._inside(INTRINSICS, u, v):
		return false
	if forward / sqrt(right * right + down * down + forward * forward) < 0.5:
		return false
	var du: float = INTRINSICS.fx * (-velocity_right * forward + right * velocity_forward) / (forward * forward)
	var dv: float = INTRINSICS.fy * (-velocity_down * forward + down * velocity_forward) / (forward * forward)
	var blur := sqrt(du * du + dv * dv) * EXPOSURE_S
	return is_finite(blur) and blur <= MAX_BLUR_PX


static func make_ray(observation: Dictionary) -> Dictionary:
	var direction: Array
	if BOUNDS_ONLY_PIXEL_CHECK:
		var pixel: Variant = observation.pixel
		if not Camera._valid_vector(pixel, 2):
			return {"reason": "invalid_input"}
		if not Camera._inside(INTRINSICS, pixel[0], pixel[1]):
			return {"reason": "outside_image"}
		var x: float = (pixel[0] - INTRINSICS.cx) / INTRINSICS.fx
		var y: float = (pixel[1] - INTRINSICS.cy) / INTRINSICS.fy
		var rd := sqrt(x * x + y * y)
		# The original zero-distortion Newton solve returns on its first
		# iteration. Preserve the multiply/divide rounding order and
		# normalization, including the exact optical-axis branch.
		if rd == 0.0:
			direction = [0.0, 0.0, 1.0]
		else:
			direction = Array(Camera._unit(PackedFloat64Array([x * rd / rd, y * rd / rd, 1.0])))
	else:
		var result := Camera.ray(INTRINSICS, observation.pixel)
		if result.has("reason"):
			return result
		direction = result.direction
	return {"origin": observation.center_enu_m,
		"direction": [direction[0], direction[2], -direction[1]]}


static func _sample(point: Array, origin: Array, velocity: Array) -> Dictionary:
	var right: float = point[0] - origin[0]
	var down: float = origin[2] - point[2]
	var forward: float = point[1] - origin[1]
	var projected := Camera._project_known_intrinsics(INTRINSICS, right, down, forward)
	if projected.has("reason"):
		return projected
	if forward / sqrt(right * right + down * down + forward * forward) < 0.5:
		return {"reason": "grazing_view"}
	var velocity_right: float = velocity[0]
	var velocity_down: float = -velocity[2]
	var velocity_forward: float = velocity[1]
	var du: float = INTRINSICS.fx * (-velocity_right * forward + right * velocity_forward) / (forward * forward)
	var dv: float = INTRINSICS.fy * (-velocity_down * forward + down * velocity_forward) / (forward * forward)
	var blur := sqrt(du * du + dv * dv) * EXPOSURE_S
	if not is_finite(blur) or blur > MAX_BLUR_PX:
		return {"reason": "motion_blur"}
	return {"pixel": projected.pixel, "blur_px": blur}
