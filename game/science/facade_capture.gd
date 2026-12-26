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
	var result := Camera.ray(INTRINSICS, observation.pixel)
	if result.has("reason"):
		return result
	var direction: Array = result.direction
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
