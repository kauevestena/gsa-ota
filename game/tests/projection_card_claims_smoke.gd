extends SceneTree
const Claims = preload("res://science/projection_card_claims.gd")
const CASES := "res://campaign/projection_card_unlock_cases.json"
const CATALOG := "res://campaign/projection_card_catalog.json"


func _initialize() -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CASES))
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	if fixture.schema_version != "0.1.0" or fixture.scope != "original_prepared_projection_card_unlock" \
			or fixture.original_revision != catalog.source.original_revision or catalog.cards.size() != 6 \
			or fixture.card_entries.size() != 6 or fixture.cases.size() != 10:
		_failed("Projection-card fixture no longer pins the original catalog")
		return
	for card: Dictionary in catalog.cards:
		if Claims.entry_for(card.id) != fixture.card_entries.get(card.id):
			_failed("Card points to the wrong Geopédia entry")
			return
	var state: Dictionary = fixture.initial
	for step: Dictionary in fixture.cases:
		var result: Dictionary
		match step.op:
			"browse":
				if Claims.entry_for(step.card_id).is_empty():
					_failed("Known read-only catalog card missing")
					return
				result = {"claimed_ids":state.claimed_ids, "unlocked_ids":state.unlocked_ids}
			"restore":
				result = {"claimed_ids":step.claimed_ids, "unlocked_ids":step.unlocked_ids}
			"pickup":
				var before := state.duplicate(true)
				result = Claims.pickup(state, step.card_id, step.temporarily_blocked)
				if before != state or result.is_empty():
					_failed("Engine claim must return a result without mutating the input")
					return
			_:
				_failed("Unknown prepared operation")
				return
		for field: String in step.expected:
			if result.get(field) != step.expected[field]:
				_failed("%s %s differs from the original case" % [step.id,field])
				return
		if result.size() != step.expected.size():
			_failed("Unexpected extra effects during the prepared case")
			return
		state = result
	for invalid: Dictionary in [
			{"claimed_ids":["unknown"],"unlocked_ids":[]},
			{"claimed_ids":["card_utm","card_utm"],"unlocked_ids":[]},
			{"claimed_ids":[],"unlocked_ids":[false]},
			{"claimed_ids":[],"unlocked_ids":[]}]:
		var block: Variant = null if invalid == {"claimed_ids":[],"unlocked_ids":[]} else false
		if not Claims.pickup(invalid,"card_utm",block).is_empty():
			_failed("Invalid inputs must fail closed")
			return
	if not Claims.pickup(state,"unrecognized",false).is_empty():
		_failed("Unknown projection card silently passed")
		return
	print("GSA_OTA_ORIGINAL_PROJECTION_CARD_CLAIMS_PASS 10")
	quit()


func _failed(why: String) -> void:
	push_error(why)
	quit(1)
