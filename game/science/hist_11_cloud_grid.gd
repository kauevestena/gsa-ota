extends RefCounted
## Ordinary HIST-11 cloud grid over prepared distinct returns. Keep coordinates
## in binary64 arrays; the clipped final cell uses its actual useful area.

const EPS := 1.0e-12


static func _edges(low: float, high: float, step: float) -> PackedFloat64Array:
	var edges := PackedFloat64Array()
	var count := ceili((high - low) / step)
	for i in count:
		edges.append(minf(low + i * step, high))
	edges.append(high)
	return edges


static func grid(footprint: Array, cell: float) -> Array[PackedFloat64Array]:
	if footprint.size() != 4 or not is_finite(cell) or cell <= 0.0:
		return []
	for value: Variant in footprint:
		if not (value is float or value is int) or not is_finite(float(value)):
			return []
	if footprint[2] <= footprint[0] or footprint[3] <= footprint[1]:
		return []
	return [_edges(footprint[0], footprint[2], cell), _edges(footprint[1], footprint[3], cell)]


static func _cell(edges: PackedFloat64Array, value: float) -> int:
	if not is_finite(value) or value < edges[0] or value > edges[-1]:
		return -1
	var lo := 0
	var hi := edges.size() - 2
	while lo < hi:
		var middle := (lo + hi + 1) >> 1
		if edges[middle] <= value:
			lo = middle
		else:
			hi = middle - 1
	return lo


static func cell_at(axes: Array[PackedFloat64Array], point: Array) -> Vector2i:
	if axes.size() != 2 or point.size() < 2:
		return Vector2i(-1, -1)
	var east := _cell(axes[0], point[0])
	var north := _cell(axes[1], point[1])
	return Vector2i(east, north) if east >= 0 and north >= 0 else Vector2i(-1, -1)


static func summarize(axes: Array[PackedFloat64Array], counts: Dictionary,
		target_density: float, min_coverage: float) -> Dictionary:
	if axes.size() != 2 or not is_finite(target_density) or target_density <= 0.0 \
			or not is_finite(min_coverage) or min_coverage < 0.0 or min_coverage > 1.0:
		return {}
	var east := axes[0]
	var north := axes[1]
	var useful_area := 0.0
	var point_count := 0
	var covered_count := 0
	var sparse: Array[Vector2i] = []
	for y in north.size() - 1:
		for x in east.size() - 1:
			var area := (east[x + 1] - east[x]) * (north[y + 1] - north[y])
			var id := Vector2i(x, y)
			var count: Variant = counts.get(id, 0)
			if not count is int or count < 0 or area <= 0.0:
				return {}
			useful_area += area
			point_count += count
			if count > 0 and count / area + EPS >= target_density:
				covered_count += 1
			else:
				sparse.append(id)
	var total_cells := (east.size() - 1) * (north.size() - 1)
	var fraction := float(covered_count) / total_cells
	var mean := point_count / useful_area
	return {"useful_area": useful_area, "points": point_count, "covered": covered_count, "total": total_cells,
		"mean_density": mean, "coverage_pass": point_count > 0 and fraction + EPS >= min_coverage,
		"density_pass": point_count > 0 and mean + EPS >= target_density, "sparse_cells": sparse}
