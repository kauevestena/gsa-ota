extends RefCounted
## Prepared HIST-07 panel exercise; no capture, height form, or delivery.
const Corridor := preload("res://science/port_works_office_panels.gd")
const NOMINAL := 105.6
const PANELS := [[500650.0, 7401200.0, NOMINAL - .08],
	[500680.0, 7401200.0, NOMINAL - .12], [500710.0, 7401200.0, NOMINAL - .16]]
const DATA := "res://campaign/hist_07_viaduct_panel_inputs.json"
const SUITE := "hist-07-underside-panels/0.1.0"


static func prepared_rows(case: Dictionary) -> Array:
	var rows := []
	var residuals: Variant = case.get("residuals_m")
	if not residuals is Array or residuals.size() != PANELS.size():
		return rows
	for v: Variant in residuals:
		if not (v is int or v is float) or not is_finite(float(v)):
			return []
	for index in PANELS.size():
		var ref: Array = PANELS[index]
		for epoch in 5:
			var middle_last := index == 1 and epoch == 4
			var east_last := index == 2 and epoch == 4
			if (middle_last and case.get("drop_middle_last", false)) \
					or (east_last and case.get("drop_east_last", false)):
				continue
			var id_slot := 3 if middle_last and case.get("repeat_middle_id", false) else epoch
			var time_slot := 3 if middle_last and case.get("repeat_middle_time", false) else epoch
			rows.append({"id":index*5 + id_slot, "time_s":time_slot*.01, "return_number":1,
				"east":ref[0], "north":ref[1], "up":ref[2] + residuals[index]})
	return rows


static func review(samples: Array) -> Dictionary:
	return Corridor.review_panels(samples, PANELS, NOMINAL)
