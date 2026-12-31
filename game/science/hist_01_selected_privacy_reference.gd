extends RefCounted
## Prepared selected-record reference only; never evaluates actual raw captures,
## authorizes a mask, approves a product or writes a career state.

static func source_for(fixture: Dictionary, scenario: Dictionary) -> Array:
	var source: Array = fixture.protected.duplicate(true)
	for record: Dictionary in source:
		if scenario.get("all_rejected", false):
			record.valid = false
			record.facades = []
			record.cells = []
		for key: String in scenario.overrides.get(record.id, {}):
			record[key] = scenario.overrides[record.id][key]
	return source


static func review(source: Array, recipe: String, submission: Dictionary) -> Dictionary:
	if recipe not in ["keep-all", "prune-rejected"]:
		return {}
	var records := {}
	var valid: Array[String] = []
	for record: Variant in source:
		if not record is Dictionary or not record.get("id") is String \
				or record.id.is_empty() or not record.get("valid") is bool:
			return {}
		if records.has(record.id):
			if records[record.id] != record:
				return {}
			continue
		records[record.id] = record
		if record.valid:
			valid.append(record.id)
	var ids: Array = valid if recipe == "prune-rejected" and not valid.is_empty() else records.keys()
	ids.sort()
	if ids.is_empty():
		return {}
	var cells := {}
	var facades := {}
	var privacy := true
	var fmt: bool = submission.get("schema_version") == 1 and submission.get("delivery_format") == "gsa_bundle_v1" \
			and submission.get("full_texture_persisted") == false and submission.get("corrupt_sample_errors") == []
	var allowed := {}
	for index in range(1, 21):
		var facade := "facade_%02d" % index
		allowed[facade] = true
	for id: String in ids:
		var record: Dictionary = records[id]
		if not record.get("masks") is Array or not record.get("privacy_required_targets") is Array \
				or not record.get("facades") is Array or not record.get("cells") is Array:
			return {}
		var applied := {}
		for mask: Variant in record.masks:
			if not mask is Dictionary or not mask.get("target") is String or mask.target.is_empty() \
					or not mask.get("applied") is bool:
				return {}
			if mask.applied:
				applied[mask.target] = true
			else:
				privacy = false
		for target: Variant in record.privacy_required_targets:
			if not target is String or target.is_empty():
				return {}
			if not applied.has(target):
				privacy = false
		fmt = fmt and record.get("full_texture_persisted") == false and record.get("thumbnail_full_texture_persisted") == false
		if record.valid:
			for facade: String in record.facades:
				if allowed.has(facade):
					facades[facade] = true
			for cell: String in record.cells:
				var parts := cell.split("/")
				if parts.size() == 4 and parts[0] == "coverage" and allowed.has(parts[1]) \
						and parts[2] in ["0", "1", "2", "3"] and parts[3] == "0":
					cells[cell] = true
	return {"selected_photo_ids": ids, "valid_photo_count": valid.size(), "reviewed_photo_count": ids.size(),
		"coverage_cells": cells.size(), "required_facade_count": facades.size(), "area_passed": cells.size() >= 72,
		"all_facades_passed": facades.size() == 20, "valid_fraction_passed": valid.size() * 5 >= ids.size() * 4,
		"privacy_redacted": privacy, "format_valid": fmt}


static func lesson(fixture: Dictionary, portuguese: bool) -> String:
	var reject := source_for(fixture, fixture.cases[0])
	var retained := source_for(fixture, fixture.cases[1])
	var all_failed := source_for(fixture, fixture.cases[2])
	var keep := review(reject, "keep-all", fixture.source_format)
	var prune := review(reject, "prune-rejected", fixture.source_format)
	var retained_prune := review(retained, "prune-rejected", fixture.source_format)
	var failed_prune := review(all_failed, "prune-rejected", fixture.source_format)
	if portuguese:
		return "%d/%d: rejeitada sem máscara, falha. Filtrar: %d/%d, privacidade passa. Retida sem máscara: %d/%d, falha. Todas rejeitadas: %d/%d." % [
			keep.valid_photo_count, keep.reviewed_photo_count, prune.valid_photo_count, prune.reviewed_photo_count,
			retained_prune.valid_photo_count, retained_prune.reviewed_photo_count, failed_prune.valid_photo_count, failed_prune.reviewed_photo_count]
	return "%d/%d: rejected unmasked, fails. Prune: %d/%d, privacy passes. Retained unmasked: %d/%d, fails. All rejected: %d/%d." % [
		keep.valid_photo_count, keep.reviewed_photo_count, prune.valid_photo_count, prune.reviewed_photo_count,
		retained_prune.valid_photo_count, retained_prune.reviewed_photo_count, failed_prune.valid_photo_count, failed_prune.reviewed_photo_count]
