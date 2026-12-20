extends SceneTree

const Park = preload("res://campaign/park_sprint.gd")
const PATH := "res://tests/fixtures/park_sprint/head_attitude.json"


func _initialize() -> void:
	var fixture: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not fixture is Dictionary or fixture.get("suite") != "gimbalina-head-attitude/0.1.0" \
			or fixture.get("source_revision") != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" \
			or fixture.get("angles") != "radians":
		quit(1)
		return
	for c: Dictionary in fixture.attitude:
		var residual := Park.head_attitude(c.stress, c.phase, c.dt_s, c.body[0], c.body[1])
		if not _near(residual[0], c.residual[0], c.id + " pitch") \
				or not _near(residual[1], c.residual[1], c.id + " roll") \
				or not _near(residual[2], fposmod(c.phase + TAU * 4.5 * c.dt_s, TAU), c.id + " phase"):
			return
		var run := Park.new()
		if not run.step(1.0, [-1, 0], [0, 0], "bicycle", 0, 0, false) \
				or not run.step(c.dt_s, [0, 0], [1, 0], "bicycle", rad_to_deg(residual[0]), rad_to_deg(residual[1]), false):
			quit(1)
			return
		var result := run.summary()
		if result.samples != 1 or result.stable != int(c.steady):
			push_error(c.id + ": unexpected stability sample")
			quit(1)
			return
	for c: Dictionary in fixture.bank:
		if not _near(Park.body_roll(c.mode, c.riding, c.old_heading, c.heading, c.dt_s,
				c.speed, c.steer, c.old_bank), c.expected_roll, c.id):
			return
	print("GSA_OTA_PARK_SPRINT_HEAD_PASS %d" % (fixture.attitude.size() + fixture.bank.size()))
	quit()


func _near(actual: float, expected: float, label: String) -> bool:
	if absf(actual - expected) < 1e-10:
		return true
	push_error("%s: %s vs %s" % [label, actual, expected])
	quit(1)
	return false
