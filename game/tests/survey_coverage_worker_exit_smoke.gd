extends SceneTree
## Use the production exit hook to drain a queued glyph-style task. Neither
## this simulated worker nor the exit path may publish anything to the HUD.

const Card = preload("res://street/survey_status_card.gd")

class Receipt extends RefCounted:
	var finished := false

class DelayedPreparation extends Card.CoverageGlyphPreparation:
	var receipt := Receipt.new()
	var gate := Semaphore.new()
	var live_task := -1

	func _ready() -> void:
		_task = WorkerThreadPool.add_task(_complete.bind(receipt, gate), false, "Coverage shutdown witness")
		live_task = _task

	static func _complete(output: Receipt, semaphore: Semaphore) -> void:
		semaphore.wait()
		# This delay stands in for a glyph task still finishing as the
		# player exits. No test sleeps or timing thresholds in gameplay.
		OS.delay_msec(12)
		output.finished = true


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var coverage := Card.CoverageLine.new()
	root.add_child(coverage)
	var font := ThemeDB.get_default_theme().get_font("font", "Label")
	var node := DelayedPreparation.new(font, coverage)
	root.add_child(node)
	if node.live_task < 0 or WorkerThreadPool.is_task_completed(node.live_task):
		push_error("No pending glyph-style work at shutdown")
		quit(1)
		return
	# Let the worker finish, but do not yield or let its normal poll run.
	# An implementation without the teardown join leaves the ID set.
	node.gate.post()
	var prior_seed := Card.CoverageLine._resume_seed_row
	root.remove_child(node)
	if node._task != -1 or not node.receipt.finished or Card.CoverageLine._resume_seed_row != prior_seed:
		if node._task >= 0:
			WorkerThreadPool.wait_for_task_completion(node._task)
			node._task = -1
		node.free()
		coverage.free()
		push_error("Shutdown did not drain the task without publishing its result")
		quit(1)
		return
	node.free()
	coverage.free()
	print("GSA_OTA_HUD_WORKER_EXIT_PASS")
	quit()
